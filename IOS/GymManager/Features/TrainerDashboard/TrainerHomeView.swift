import SwiftUI

@MainActor
final class TrainerHomeViewModel: ObservableObject {
    @Published var snapshot: TrainerHomeSnapshot?
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            snapshot = try await GymManagerRepository.shared.homeSnapshot()
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile aggiornare la Home.").localizedDescription
        }
    }
}

struct TrainerHomeView: View {
    let user: GMUser
    @StateObject private var model = TrainerHomeViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                GMAsyncContent(value: model.snapshot, isLoading: model.isLoading, error: model.error) {
                    Task { await model.load() }
                } content: { snapshot in
                    content(snapshot)
                } empty: {
                    GMEmptyState(symbol: "rectangle.stack", title: "Home vuota", message: "Trascina verso il basso per aggiornare.")
                }
                .padding(GMSpacing.large)
            }
            .background(GMColors.canvas)
            .navigationTitle("Home")
            .refreshable { await model.load() }
            .task { if model.snapshot == nil { await model.load() } }
        }
    }

    @ViewBuilder
    private func content(_ snapshot: TrainerHomeSnapshot) -> some View {
        VStack(alignment: .leading, spacing: GMSpacing.xLarge) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ciao, \(user.displayName)").font(GMTypography.pageTitle)
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: GMSpacing.medium) {
                KPIView(title: "Clienti attivi", value: "\(snapshot.activeClients)", symbol: "person.2.fill", tint: GMColors.brand)
                KPIView(title: "Appuntamenti", value: "\(snapshot.appointmentsToday.filter { $0.status == .scheduled }.count)", symbol: "calendar", tint: GMColors.info)
            }

            GMSectionHeader(title: "Prossimo appuntamento")
            if let next = snapshot.appointmentsToday.first(where: { $0.status == .scheduled && ($0.startDate ?? .distantPast) > Date() }) {
                GMCard {
                    HStack(spacing: GMSpacing.large) {
                        VStack {
                            Text(GMDate.displayTime(next.startsAt)).font(.title3.bold()).foregroundStyle(GMColors.brand)
                            Text(GMFormat.duration(start: next.startDate, end: next.endDate)).font(.caption).foregroundStyle(.secondary)
                        }
                        Divider().frame(height: 46)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(next.clientName).font(.headline)
                            Text(next.title).foregroundStyle(.secondary)
                            GMBadge(text: next.appointmentType.label, tint: GMColors.info)
                        }
                        Spacer()
                    }
                }
            } else {
                GMEmptyState(symbol: "calendar.badge.checkmark", title: "Nessun altro appuntamento", message: "La giornata non ha altri impegni programmati.")
                    .frame(minHeight: 150)
            }

            GMSectionHeader(title: "Agenda", subtitle: "Le prossime attività da completare")
            GMCard {
                if snapshot.openTasks.isEmpty {
                    Text("Nessuna attività aperta").foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(snapshot.openTasks) { task in
                            HStack(alignment: .top, spacing: GMSpacing.medium) {
                                Circle().fill(priorityColor(task.normalizedPriority)).frame(width: 9, height: 9).padding(.top, 6)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(task.displayTitle).font(.subheadline.weight(.semibold))
                                    Text(task.taskDate.map(GMDate.displayDate) ?? "Senza data").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                GMBadge(text: task.normalizedPriority.label, tint: priorityColor(task.normalizedPriority))
                            }
                            .padding(.vertical, GMSpacing.small)
                            if task.id != snapshot.openTasks.last?.id { Divider() }
                        }
                    }
                }
            }

            NavigationLink {
                PaymentsView()
            } label: {
                PaymentSummaryCard(subscriptions: snapshot.subscriptions)
            }
            .buttonStyle(.plain)
        }
    }

    private func priorityColor(_ priority: AgendaPriority) -> Color {
        switch priority { case .high: GMColors.brand; case .normal: GMColors.warning; case .low: GMColors.success }
    }
}

private struct KPIView: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        GMCard {
            VStack(alignment: .leading, spacing: GMSpacing.small) {
                Image(systemName: symbol).font(.title2).foregroundStyle(tint)
                Text(value).font(.system(size: 34, weight: .bold, design: .rounded))
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PaymentSummaryCard: View {
    let subscriptions: [ClientSubscription]

    private var overdue: Int {
        subscriptions.filter { subscription in
            guard let date = GMDate.fromDateKey(subscription.expiresOn) else { return false }
            return date < GMDate.startOfDay(Date()) && subscription.status == "active"
        }.count
    }

    private var dueSoon: Int {
        let today = GMDate.startOfDay(Date())
        let limit = GMDate.calendar.date(byAdding: .day, value: 14, to: today) ?? today
        return subscriptions.filter { subscription in
            guard let date = GMDate.fromDateKey(subscription.expiresOn) else { return false }
            return date >= today && date <= limit && subscription.status == "active"
        }.count
    }

    var body: some View {
        GMCard {
            HStack(spacing: GMSpacing.large) {
                Image(systemName: "creditcard.fill").font(.title2).foregroundStyle(GMColors.warning)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Pagamenti").font(.headline).foregroundStyle(.primary)
                    Text("\(overdue) scaduti · \(dueSoon) in scadenza").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
        }
    }
}
