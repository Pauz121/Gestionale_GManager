import SwiftUI

@MainActor
final class PaymentsViewModel: ObservableObject {
    @Published var subscriptions: [ClientSubscription] = []
    @Published var payments: [Payment] = []
    @Published var isLoading = false
    @Published var error: String?

    func load(clientID: UUID? = nil) async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            async let subscriptionRows = GymManagerRepository.shared.subscriptions(clientID: clientID)
            async let paymentRows = GymManagerRepository.shared.payments(clientID: clientID)
            let result = try await (subscriptionRows, paymentRows)
            subscriptions = result.0
            payments = result.1
        }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare i pagamenti.").localizedDescription }
    }

    func renew(_ subscription: ClientSubscription, paidOn: Date, amountCents: Int, notes: String?) async throws {
        try await GymManagerRepository.shared.renewSubscription(id: subscription.id, paidOn: paidOn, amountCents: amountCents, notes: notes)
    }
}

struct PaymentsView: View {
    var clientID: UUID?
    @StateObject private var model = PaymentsViewModel()
    @State private var renewal: ClientSubscription?

    var body: some View {
        List {
            if model.isLoading && model.subscriptions.isEmpty && model.payments.isEmpty {
                GMLoadingView()
            } else if let error = model.error, model.subscriptions.isEmpty && model.payments.isEmpty {
                GMErrorView(message: error) { Task { await model.load(clientID: clientID) } }
            } else if model.subscriptions.isEmpty && model.payments.isEmpty {
                GMEmptyState(symbol: "creditcard", title: "Nessun abbonamento", message: "Non risultano abbonamenti per questo cliente.")
            } else {
                subscriptionSection("Scaduti", rows: model.subscriptions.filter(isOverdue))
                subscriptionSection("In scadenza", rows: model.subscriptions.filter(isDueSoon))
                subscriptionSection("Attivi", rows: model.subscriptions.filter { !isOverdue($0) && !isDueSoon($0) })
                if !model.payments.isEmpty {
                    Section("Pagamenti recenti") {
                        ForEach(model.payments.prefix(30)) { payment in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(payment.client?.fullName ?? "Cliente").font(.headline)
                                    Spacer()
                                    Text(GMFormat.currency(cents: payment.amountCents, code: payment.currency)).font(.headline)
                                }
                                Text(payment.paidAt.flatMap(GMDate.fromISO)?.formatted(date: .abbreviated, time: .omitted) ?? GMDate.displayDate(payment.dueDate))
                                    .font(.subheadline).foregroundStyle(.secondary)
                                HStack {
                                    GMBadge(text: payment.status, tint: payment.status == "paid" ? GMColors.success : GMColors.warning)
                                    if let method = payment.method { Text(method).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .navigationTitle("Pagamenti")
        .gmPageBackground()
        .refreshable { await model.load(clientID: clientID) }
        .task { await model.load(clientID: clientID) }
        .sheet(item: $renewal) { subscription in
            RenewalSheet(subscription: subscription) { date, cents, notes in
                try await model.renew(subscription, paidOn: date, amountCents: cents, notes: notes)
                await model.load(clientID: clientID)
            }
        }
    }

    @ViewBuilder
    private func subscriptionSection(_ title: String, rows: [ClientSubscription]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { row in
                    Button { renewal = row } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(row.client?.fullName ?? "Cliente").font(.headline).foregroundStyle(.primary)
                                Spacer()
                                GMBadge(text: isOverdue(row) ? "Scaduto" : row.status, tint: isOverdue(row) ? GMColors.brand : GMColors.success)
                            }
                            Text(row.planType).foregroundStyle(.secondary)
                            LabeledContent("Scadenza", value: GMDate.displayDate(row.expiresOn))
                            LabeledContent("Importo", value: GMFormat.currency(cents: row.amountCents, code: row.currency))
                        }
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func isOverdue(_ row: ClientSubscription) -> Bool {
        guard let date = GMDate.fromDateKey(row.expiresOn) else { return false }
        return date < GMDate.startOfDay(Date()) && row.status == "active"
    }

    private func isDueSoon(_ row: ClientSubscription) -> Bool {
        guard let date = GMDate.fromDateKey(row.expiresOn) else { return false }
        let start = GMDate.startOfDay(Date())
        let end = GMDate.calendar.date(byAdding: .day, value: 14, to: start) ?? start
        return date >= start && date <= end && row.status == "active"
    }
}

private struct RenewalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let subscription: ClientSubscription
    let save: (Date, Int, String?) async throws -> Void
    @State private var paidOn = Date()
    @State private var amount: String
    @State private var notes = ""
    @State private var isSaving = false
    @State private var error: String?

    init(subscription: ClientSubscription, save: @escaping (Date, Int, String?) async throws -> Void) {
        self.subscription = subscription
        self.save = save
        _amount = State(initialValue: String(format: "%.2f", Double(subscription.amountCents) / 100))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Pagamento") {
                    DatePicker("Data", selection: $paidOn, displayedComponents: .date)
                    TextField("Importo", text: $amount).keyboardType(.decimalPad)
                    TextField("Note", text: $notes, axis: .vertical)
                }
                if let error { Text(error).foregroundStyle(GMColors.brand) }
                Section {
                    Text("La nuova scadenza viene calcolata dalla stessa RPC usata dal gestionale Desktop.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Registra pagamento")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Salvataggio…" : "Registra") { submit() }.disabled(isSaving)
                }
            }
        }
    }

    private func submit() {
        let normalized = amount.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value > 0 else { error = "Inserisci un importo valido."; return }
        isSaving = true
        Task {
            do {
                try await save(paidOn, Int((value * 100).rounded()), notes.isEmpty ? nil : notes)
                dismiss()
            } catch {
                self.error = AppError.userFacing(error, fallback: "Registrazione non riuscita.").localizedDescription
            }
            isSaving = false
        }
    }
}
