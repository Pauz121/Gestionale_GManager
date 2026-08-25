import SwiftUI

@MainActor
final class ClientsViewModel: ObservableObject {
    @Published var clients: [Client] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true; error = nil
        defer { isLoading = false }
        do { clients = try await GymManagerRepository.shared.clients() }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare i clienti.").localizedDescription }
    }
}

struct ClientsView: View {
    let user: GMUser
    @StateObject private var model = ClientsViewModel()
    @State private var search = ""
    @State private var filter: ClientStatus? = .active

    private var filtered: [Client] {
        model.clients.filter { client in
            (filter == nil || client.status == filter) &&
            (search.isEmpty || client.fullName.localizedCaseInsensitiveContains(search) || (client.email?.localizedCaseInsensitiveContains(search) == true))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Stato", selection: $filter) {
                    Text("Tutti").tag(nil as ClientStatus?)
                    ForEach(ClientStatus.allCases, id: \.self) { Text($0.label).tag($0 as ClientStatus?) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                if model.isLoading && model.clients.isEmpty {
                    GMLoadingView()
                } else if let error = model.error, model.clients.isEmpty {
                    GMErrorView(message: error) { Task { await model.load() } }
                } else if filtered.isEmpty {
                    GMEmptyState(symbol: "person.2", title: "Nessun cliente", message: "Modifica ricerca o filtro.")
                } else {
                    ForEach(filtered) { client in
                        NavigationLink { ClientDetailView(client: client, user: user) } label: { ClientRow(client: client) }
                    }
                }
            }
            .searchable(text: $search, prompt: "Cerca cliente")
            .navigationTitle("Clienti")
            .gmPageBackground()
            .refreshable { await model.load() }
            .task { if model.clients.isEmpty { await model.load() } }
        }
    }
}

private struct ClientRow: View {
    let client: Client
    var body: some View {
        HStack(spacing: GMSpacing.medium) {
            ZStack {
                Circle().fill(GMColors.brand.opacity(0.10)).frame(width: 48, height: 48)
                Text(client.initials).font(.headline).foregroundStyle(GMColors.brand)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(client.fullName).font(.headline)
                Text(client.email ?? client.phone ?? "Nessun contatto").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            GMBadge(text: client.status.label, tint: client.status == .active ? GMColors.success : GMColors.warning)
        }
        .padding(.vertical, 4)
    }
}

enum ClientArea: String, CaseIterable, Identifiable {
    case overview = "Panoramica"
    case workout = "Allenamento"
    case nutrition = "Nutrizione"
    case photos = "Foto"
    case payments = "Pagamenti"
    var id: Self { self }
}

struct ClientDetailView: View {
    let client: Client
    let user: GMUser
    @State private var area: ClientArea

    init(client: Client, user: GMUser, initialArea: ClientArea = .overview) {
        self.client = client
        self.user = user
        _area = State(initialValue: initialArea)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GMSpacing.small) {
                    ForEach(ClientArea.allCases) { item in
                        Button(item.rawValue) { area = item }
                            .buttonStyle(.borderedProminent)
                            .tint(area == item ? GMColors.brand : Color(uiColor: .systemGray5))
                            .foregroundStyle(area == item ? .white : GMColors.ink)
                    }
                }
                .padding(.horizontal, GMSpacing.large)
                .padding(.vertical, GMSpacing.small)
            }
            Divider()
            Group {
                switch area {
                case .overview: ClientOverviewView(client: client)
                case .workout: WorkoutPlansView(client: client)
                case .nutrition: NutritionPlansView(client: client)
                case .photos: ClientPhotosView(client: client, user: user)
                case .payments: PaymentsView(clientID: client.id)
                }
            }
        }
        .background(GMColors.canvas)
        .navigationTitle(client.fullName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private final class ClientOverviewViewModel: ObservableObject {
    @Published var workoutPlans: [WorkoutPlan] = []
    @Published var nutritionPlans: [NutritionPlan] = []
    @Published var subscriptions: [ClientSubscription] = []
    @Published var progress: [ProgressEntry] = []
    @Published var isLoading = false
    @Published var error: String?

    func load(clientID: UUID) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            async let workouts = GymManagerRepository.shared.workoutPlans(clientID: clientID)
            async let nutrition = GymManagerRepository.shared.nutritionPlans(clientID: clientID)
            async let subscriptions = GymManagerRepository.shared.subscriptions(clientID: clientID)
            async let progress = GymManagerRepository.shared.progressEntries(clientID: clientID)
            let result = try await (workouts, nutrition, subscriptions, progress)
            workoutPlans = result.0
            nutritionPlans = result.1
            self.subscriptions = result.2
            self.progress = result.3
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile caricare la panoramica.").localizedDescription
        }
    }
}

private struct ClientOverviewView: View {
    let client: Client
    @StateObject private var model = ClientOverviewViewModel()

    var body: some View {
        ScrollView {
            if model.isLoading && model.workoutPlans.isEmpty { GMLoadingView() }
            else if let error = model.error { GMErrorView(message: error) { Task { await model.load(clientID: client.id) } } }
            else {
                VStack(spacing: GMSpacing.medium) {
                    GMCard {
                        HStack(spacing: GMSpacing.medium) {
                            ZStack {
                                Circle().fill(GMColors.brand.opacity(0.10)).frame(width: 50, height: 50)
                                Text(client.initials).font(.headline).foregroundStyle(GMColors.brand)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(client.fullName).font(.headline)
                                    GMBadge(text: client.status.label, tint: client.status == .active ? GMColors.success : GMColors.warning)
                                }
                                Text("Cliente dal \(GMDate.displayDate(client.startedOn))").font(.caption).foregroundStyle(.secondary)
                            }
                        }

                        Divider().padding(.vertical, 8)
                        GMSectionHeader(title: "Percorso")
                        statusLine("Allenamento", active: model.workoutPlans.contains { $0.status == "active" })
                        statusLine("Nutrizione", active: model.nutritionPlans.contains { $0.status == "active" })

                        Divider().padding(.vertical, 8)
                        if let subscription = model.subscriptions.first(where: { $0.status == "active" }) {
                            LabeledContent("Prossimo pagamento", value: GMDate.displayDate(subscription.expiresOn))
                        }
                        if let progress = model.progress.first, let weight = progress.weightKg {
                            LabeledContent("Ultimo peso", value: GMFormat.quantity(weight, unit: "kg")).padding(.top, 7)
                        }

                        Divider().padding(.vertical, 8)
                        GMSectionHeader(title: "Obiettivi")
                        Text(client.goals.flatMap { $0.isEmpty ? nil : $0 } ?? "Nessun obiettivo inserito")
                            .font(.subheadline)
                            .foregroundStyle(client.goals?.isEmpty == false ? Color.primary : Color.secondary)
                            .padding(.top, 3)
                    }
                }
                .padding(GMSpacing.large)
            }
        }
        .refreshable { await model.load(clientID: client.id) }
        .task { await model.load(clientID: client.id) }
    }

    private func statusLine(_ title: String, active: Bool) -> some View {
        HStack { Label(title, systemImage: active ? "checkmark.circle.fill" : "minus.circle"); Spacer(); Text(active ? "Sì" : "No").foregroundStyle(active ? GMColors.success : .secondary) }
            .padding(.vertical, 5)
    }
}
