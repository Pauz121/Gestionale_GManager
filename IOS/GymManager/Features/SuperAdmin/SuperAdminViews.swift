import SwiftUI

@MainActor
final class AdminDashboardViewModel: ObservableObject {
    @Published var data: AdminDashboardData?
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do { data = try await GymManagerRepository.shared.adminDashboard() }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare la dashboard amministrativa.").localizedDescription }
    }
}

@MainActor
final class AdminCreateTrainerViewModel: ObservableObject {
    @Published var username = ""
    @Published var password = ""
    @Published var passwordConfirmation = ""
    @Published var firstName = ""
    @Published var lastName = ""
    @Published var businessName = ""
    @Published var contactEmail = ""
    @Published var phone = ""
    @Published var maxClients = 25
    @Published var isSaving = false
    @Published var error: String?

    func createTrainer() async -> AdminCreatedTrainer? {
        error = nil

        do {
            let request = try validatedRequest()
            isSaving = true
            defer {
                isSaving = false
                password = ""
                passwordConfirmation = ""
            }
            return try await GymManagerRepository.shared.createTrainer(request)
        } catch {
            self.error = AppError.userFacing(
                error,
                fallback: "Creazione del Trainer non riuscita."
            ).localizedDescription
            return nil
        }
    }

    private func validatedRequest() throws -> AdminCreateTrainerRequest {
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanFirstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = contactEmail.trimmingCharacters(in: .whitespacesAndNewlines)

        guard cleanUsername.range(
            of: #"^[A-Za-z][A-Za-z0-9._-]{2,31}$"#,
            options: .regularExpression
        ) != nil else {
            throw AppError.validation("Lo username deve avere 3-32 caratteri, iniziare con una lettera e usare solo lettere, numeri, punto, trattino o underscore.")
        }
        guard !cleanFirstName.isEmpty, !cleanLastName.isEmpty else {
            throw AppError.validation("Nome e cognome sono obbligatori.")
        }
        guard password.count >= 12 else {
            throw AppError.validation("La password deve contenere almeno 12 caratteri.")
        }
        guard password == passwordConfirmation else {
            throw AppError.validation("Le due password non coincidono.")
        }
        if !cleanEmail.isEmpty,
           cleanEmail.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) == nil {
            throw AppError.validation("Inserisci un indirizzo email valido.")
        }
        guard (1...100_000).contains(maxClients) else {
            throw AppError.validation("Il limite clienti deve essere compreso tra 1 e 100.000.")
        }

        return AdminCreateTrainerRequest(
            username: cleanUsername,
            password: password,
            firstName: cleanFirstName,
            lastName: cleanLastName,
            businessName: optionalValue(businessName),
            contactEmail: cleanEmail.isEmpty ? nil : cleanEmail,
            phone: optionalValue(phone),
            maxClients: maxClients
        )
    }

    private func optionalValue(_ value: String) -> String? {
        let cleanValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleanValue.isEmpty ? nil : cleanValue
    }
}

struct AdminDashboardView: View {
    @StateObject private var model = AdminDashboardViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                GMAsyncContent(value: model.data, isLoading: model.isLoading, error: model.error) {
                    Task { await model.load() }
                } content: { data in
                    VStack(alignment: .leading, spacing: GMSpacing.xLarge) {
                        Text("Panoramica account Trainer").font(.title3.bold())
                        GMCard {
                            HStack(spacing: 0) {
                                AdminKPI(title: "Trainer totali", value: data.stats.totalTrainers, symbol: "person.3.fill", tint: GMColors.brand)
                                Divider().frame(height: 92).padding(.horizontal, GMSpacing.medium)
                                AdminKPI(title: "Trainer online", value: data.stats.onlineTrainers, symbol: "dot.radiowaves.left.and.right", tint: GMColors.success)
                            }
                        }
                    }
                    .padding(GMSpacing.large)
                } empty: {
                    GMEmptyState(symbol: "chart.bar", title: "Nessun dato", message: "Aggiorna la dashboard.")
                }
            }
            .background(GMColors.canvas)
            .navigationTitle("Super Admin")
            .refreshable { await model.load() }
            .task { if model.data == nil { await model.load() } }
        }
    }
}

private struct AdminKPI: View {
    let title: String
    let value: Int
    let symbol: String
    let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.title2).foregroundStyle(tint)
            Text("\(value)").font(.system(size: 32, weight: .bold, design: .rounded)).padding(.top, 4)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct AdminActivitiesView: View {
    @StateObject private var model = AdminDashboardViewModel()

    var body: some View {
        NavigationStack {
            List {
                if model.isLoading && model.data == nil { GMLoadingView() }
                else if let error = model.error, model.data == nil { GMErrorView(message: error) { Task { await model.load() } } }
                else if let activities = model.data?.activity, !activities.isEmpty {
                    ForEach(activities) { activity in
                        HStack(alignment: .top, spacing: GMSpacing.medium) {
                            Circle().fill(GMColors.brand).frame(width: 7, height: 7).padding(.top, 6)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(activity.action).font(.subheadline)
                                Text(GMDate.fromISO(activity.createdAt)?.formatted(date: .abbreviated, time: .shortened) ?? activity.createdAt)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                } else {
                    GMEmptyState(symbol: "clock.arrow.circlepath", title: "Nessuna attività recente", message: "Le nuove attività amministrative compariranno qui.")
                }
            }
            .navigationTitle("Attività recenti")
            .gmPageBackground()
            .refreshable { await model.load() }
            .task { if model.data == nil { await model.load() } }
        }
    }
}

struct AdminTrainersView: View {
    @StateObject private var model = AdminDashboardViewModel()
    @State private var search = ""
    @State private var isPresentingCreateTrainer = false
    @State private var createdTrainer: AdminCreatedTrainer?
    @State private var createdUsername: String?

    private var trainers: [AdminTrainerSummary] {
        guard let rows = model.data?.trainers else { return [] }
        return rows.filter { search.isEmpty || $0.displayName.localizedCaseInsensitiveContains(search) || $0.username.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List {
                if model.isLoading && model.data == nil { GMLoadingView() }
                else if let error = model.error, model.data == nil { GMErrorView(message: error) { Task { await model.load() } } }
                else if trainers.isEmpty { GMEmptyState(symbol: "person.3", title: "Nessun Trainer", message: "Non risultano account corrispondenti.") }
                else {
                    ForEach(trainers) { trainer in
                        NavigationLink { AdminTrainerDetailView(trainer: trainer, onlineWindow: model.data?.onlineWindowSeconds ?? 180) } label: {
                            AdminTrainerRow(trainer: trainer, onlineWindow: model.data?.onlineWindowSeconds ?? 180)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Cerca Trainer")
            .navigationTitle("Trainer")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isPresentingCreateTrainer = true
                    } label: {
                        Label("Nuovo Trainer", systemImage: "person.badge.plus")
                    }
                    .accessibilityHint("Apre il modulo per registrare un nuovo account Trainer")
                }
            }
            .gmPageBackground()
            .refreshable { await model.load() }
            .task { if model.data == nil { await model.load() } }
            .sheet(isPresented: $isPresentingCreateTrainer, onDismiss: {
                guard let trainer = createdTrainer else { return }
                createdTrainer = nil
                createdUsername = trainer.username
                Task { await model.load() }
            }) {
                AdminCreateTrainerView { trainer in
                    createdTrainer = trainer
                }
            }
            .alert(
                "Trainer creato",
                isPresented: Binding(
                    get: { createdUsername != nil },
                    set: { if !$0 { createdUsername = nil } }
                )
            ) {
                Button("OK") { createdUsername = nil }
            } message: {
                Text("L’account @\(createdUsername ?? "") è attivo e può accedere a GymManager.")
            }
        }
    }
}

private struct AdminCreateTrainerView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = AdminCreateTrainerViewModel()

    let onCreated: (AdminCreatedTrainer) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Username", text: $model.username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("Password", text: $model.password)
                        .textContentType(.newPassword)
                    SecureField("Conferma password", text: $model.passwordConfirmation)
                        .textContentType(.newPassword)
                } header: {
                    Text("Accesso")
                } footer: {
                    Text("Lo username deve essere univoco. La password deve contenere almeno 12 caratteri e non viene salvata nell’app.")
                }

                Section("Informazioni Trainer") {
                    TextField("Nome", text: $model.firstName)
                        .textContentType(.givenName)
                    TextField("Cognome", text: $model.lastName)
                        .textContentType(.familyName)
                    TextField("Attività / studio (opzionale)", text: $model.businessName)
                        .textContentType(.organizationName)
                    TextField("Email di contatto (opzionale)", text: $model.contactEmail)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                    TextField("Telefono (opzionale)", text: $model.phone)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                }

                Section {
                    Stepper(value: $model.maxClients, in: 1...100_000) {
                        LabeledContent("Numero massimo clienti", value: "\(model.maxClients)")
                    }
                } header: {
                    Text("Limite clienti")
                } footer: {
                    Text("Il limite considera tutti i clienti registrati dal Trainer e potrà essere modificato dal Super Admin.")
                }

                Section {
                    Label(
                        "L’account creato dal Super Admin viene attivato immediatamente.",
                        systemImage: "checkmark.shield.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(GMColors.success)
                }

                if let error = model.error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(GMColors.brand)
                            .accessibilityLabel("Errore: \(error)")
                    }
                }
            }
            .navigationTitle("Nuovo Trainer")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(model.isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .disabled(model.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            if let trainer = await model.createTrainer() {
                                onCreated(trainer)
                                dismiss()
                            }
                        }
                    } label: {
                        if model.isSaving {
                            ProgressView()
                        } else {
                            Text("Crea")
                        }
                    }
                    .disabled(model.isSaving)
                }
            }
        }
    }
}

private struct AdminTrainerRow: View {
    let trainer: AdminTrainerSummary
    let onlineWindow: Int
    var body: some View {
        VStack(alignment: .leading, spacing: GMSpacing.medium) {
            HStack(spacing: GMSpacing.medium) {
                ZStack {
                    Circle().fill(GMColors.brand.opacity(0.10)).frame(width: 48, height: 48)
                    Text(initials).font(.headline).foregroundStyle(GMColors.brand)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(trainer.displayName).font(.headline)
                    Text("@\(trainer.username)").font(.subheadline).foregroundStyle(.secondary)
                    Text(lastAccessText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 5) {
                    GMBadge(text: trainer.status.rawValue, tint: trainer.status == .active ? GMColors.success : GMColors.warning)
                    Label(isOnline ? "Online" : "Offline", systemImage: "circle.fill")
                        .font(.caption2).foregroundStyle(isOnline ? GMColors.success : .secondary)
                }
            }
            HStack(spacing: GMSpacing.small) {
                metric("ATTIVI", trainer.activeClientCount)
                metric("TOTALI", trainer.clientCount)
                metric("LIMITE", trainer.maxClients)
            }
        }
        .padding(.vertical, 5)
    }

    private func metric(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text("\(value)").font(.subheadline.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8).background(GMColors.canvas).clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var initials: String { [trainer.firstName.first, trainer.lastName.first].compactMap { $0 }.map(String.init).joined() }
    private var lastAccessText: String {
        guard let value = trainer.lastLoginAt else { return "Ultimo accesso non disponibile" }
        let date = GMDate.fromISO(value)?.formatted(date: .abbreviated, time: .shortened) ?? value
        return "Ultimo accesso: \(date)"
    }
    private var isOnline: Bool {
        guard let value = trainer.lastSeenAt, let date = GMDate.fromISO(value) else { return false }
        return Date().timeIntervalSince(date) <= Double(onlineWindow)
    }
}

private struct AdminTrainerDetailView: View {
    let trainer: AdminTrainerSummary
    let onlineWindow: Int
    var body: some View {
        List {
            Section {
                LabeledContent("Nome", value: trainer.displayName)
                LabeledContent("Username", value: trainer.username)
                LabeledContent("Stato", value: trainer.status.rawValue)
                LabeledContent("Presenza", value: isOnline ? "Online" : "Offline")
                if let lastLogin = trainer.lastLoginAt { LabeledContent("Ultimo accesso", value: GMDate.fromISO(lastLogin)?.formatted(date: .abbreviated, time: .shortened) ?? lastLogin) }
            }
            Section("Dati aggregati") {
                LabeledContent("Clienti attivi", value: "\(trainer.activeClientCount)")
                LabeledContent("Clienti totali", value: "\(trainer.clientCount)")
                LabeledContent("Limite clienti", value: "\(trainer.maxClients)")
                ProgressView(value: Double(trainer.clientCount), total: Double(max(1, trainer.maxClients))) {
                    Text("Utilizzo limite")
                } currentValueLabel: {
                    Text("\(trainer.clientCount) / \(trainer.maxClients)")
                }
                .tint(trainer.clientCount >= trainer.maxClients ? GMColors.brand : GMColors.success)
            }
            Section {
                Label("Per privacy, l’app amministrativa non espone questionari, foto, note o piani completi dei clienti.", systemImage: "hand.raised.fill")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(trainer.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .gmPageBackground()
    }

    private var isOnline: Bool {
        guard let value = trainer.lastSeenAt, let date = GMDate.fromISO(value) else { return false }
        return Date().timeIntervalSince(date) <= Double(onlineWindow)
    }
}
