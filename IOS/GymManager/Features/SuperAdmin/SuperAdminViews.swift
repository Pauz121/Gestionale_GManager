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
            .gmPageBackground()
            .refreshable { await model.load() }
            .task { if model.data == nil { await model.load() } }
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
