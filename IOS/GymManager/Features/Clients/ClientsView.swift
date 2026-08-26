import Charts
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
                        Button { area = item } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(area == item ? .semibold : .regular))
                                .foregroundStyle(area == item ? GMColors.brand : Color.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(area == item ? GMColors.brand.opacity(0.09) : Color.clear)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, GMSpacing.large)
                .padding(.vertical, GMSpacing.small)
            }
            Divider()
            Group {
                switch area {
                case .overview: ClientOverviewView(client: client, selectedArea: $area)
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
    @Binding var selectedArea: ClientArea
    @StateObject private var model = ClientOverviewViewModel()

    private var activeWorkout: WorkoutPlan? { model.workoutPlans.first { $0.status == "active" } }
    private var activeNutrition: NutritionPlan? { model.nutritionPlans.first { $0.status == "active" } }
    private var activeSubscription: ClientSubscription? { model.subscriptions.first { $0.status == "active" } }
    private var latestProgress: ProgressEntry? { model.progress.first }

    private var weightChange: Double? {
        guard let latest = latestProgress?.weightKg else { return nil }
        let reference = client.initialWeightKg ?? model.progress.last?.weightKg
        guard let reference else { return nil }
        return latest - reference
    }

    private var goals: [String] {
        guard let raw = client.goals?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return [] }
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.isEmpty ? [raw] : lines
    }

    var body: some View {
        ScrollView {
            if model.isLoading && model.workoutPlans.isEmpty { GMLoadingView() }
            else if let error = model.error { GMErrorView(message: error) { Task { await model.load(clientID: client.id) } } }
            else {
                VStack(alignment: .leading, spacing: 0) {
                    clientHeader
                    sectionDivider
                    kpiHeader
                    sectionDivider
                    pathSection
                    sectionDivider
                    trendSection
                    sectionDivider
                    subscriptionSection
                    sectionDivider
                    goalsSection
                }
                .background(Color(uiColor: .systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: GMRadius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: GMRadius.card, style: .continuous)
                        .stroke(GMColors.line, lineWidth: 1)
                }
                .padding(.horizontal, GMSpacing.medium)
                .padding(.vertical, GMSpacing.small)
            }
        }
        .refreshable { await model.load(clientID: client.id) }
        .task { await model.load(clientID: client.id) }
    }

    private var clientHeader: some View {
        HStack(spacing: GMSpacing.medium) {
            ZStack {
                Circle().fill(GMColors.brand.opacity(0.10)).frame(width: 52, height: 52)
                Text(client.initials).font(.headline).foregroundStyle(GMColors.brand)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(client.fullName).font(.title3.bold())
                Text("Cliente dal \(GMDate.displayDate(client.startedOn))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            GMBadge(text: client.status.label, tint: client.status == .active ? GMColors.success : GMColors.warning)
        }
        .padding(GMSpacing.large)
    }

    private var kpiHeader: some View {
        HStack(spacing: 0) {
            overviewMetric(
                value: latestProgress?.weightKg.map { GMFormat.quantity($0, unit: "kg") } ?? "—",
                label: "Ultimo peso"
            )
            Divider().frame(height: 44).padding(.horizontal, GMSpacing.medium)
            overviewMetric(
                value: activeSubscription.map { GMDate.displayDate($0.expiresOn) } ?? "—",
                label: "Prossimo pagamento"
            )
        }
        .padding(.horizontal, GMSpacing.large)
        .padding(.vertical, GMSpacing.medium)
    }

    private var pathSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("PERCORSO")
            pathRow(
                title: "Allenamento",
                subtitle: activeWorkout.map { "\($0.title) · Settimana \($0.effectiveWeek) di \($0.durationWeeks ?? 1)" },
                active: activeWorkout != nil,
                destination: .workout
            )
            Divider().padding(.leading, 38)
            pathRow(
                title: "Nutrizione",
                subtitle: activeNutrition.map { plan in
                    let kcal = plan.calculatedTargetKcal ?? plan.targetKcal
                    return kcal.map { "\(plan.name) · \($0.formatted(.number.precision(.fractionLength(0)))) kcal" } ?? plan.name
                },
                active: activeNutrition != nil,
                destination: .nutrition
            )
        }
        .padding(GMSpacing.large)
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: GMSpacing.medium) {
            sectionTitle("ANDAMENTO")
            if let latest = latestProgress {
                HStack(spacing: GMSpacing.small) {
                    if let weight = latest.weightKg {
                        trendMetric("Peso", GMFormat.quantity(weight, unit: "kg"))
                    }
                    if let change = weightChange {
                        let prefix = change > 0 ? "+" : ""
                        trendMetric("Variazione", "\(prefix)\(change.formatted(.number.precision(.fractionLength(0...1)))) kg")
                    }
                    if let bodyFat = latest.measurements?.bodyFatPercent {
                        trendMetric("Massa grassa", "\(bodyFat.formatted(.number.precision(.fractionLength(0...1))))%")
                    }
                }

                let chartEntries = model.progress.reversed().filter { $0.weightKg != nil }
                if chartEntries.count > 1 {
                    Chart(Array(chartEntries)) { entry in
                        if let date = GMDate.fromISO(entry.recordedAt), let weight = entry.weightKg {
                            LineMark(x: .value("Data", date), y: .value("Peso", weight))
                                .foregroundStyle(GMColors.brand)
                                .interpolationMethod(.catmullRom)
                            PointMark(x: .value("Data", date), y: .value("Peso", weight))
                                .foregroundStyle(GMColors.brand)
                        }
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(height: 76)
                    .accessibilityLabel("Andamento del peso nel tempo")
                }
            } else {
                Text("Nessuna misurazione disponibile")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(GMSpacing.large)
    }

    private var subscriptionSection: some View {
        VStack(alignment: .leading, spacing: GMSpacing.small) {
            sectionTitle("ABBONAMENTO")
            if let subscription = activeSubscription {
                Text("\(subscription.planType.capitalized) · \(subscription.paymentMethod.capitalized)")
                    .font(.subheadline.weight(.semibold))
                Text("Prossima scadenza")
                    .font(.caption).foregroundStyle(.secondary)
                Text(GMDate.displayDate(subscription.expiresOn))
                    .font(.subheadline)
            } else {
                Text("Nessun abbonamento attivo")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(GMSpacing.large)
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: GMSpacing.small) {
            sectionTitle("OBIETTIVI")
            if goals.isEmpty {
                Text("Nessun obiettivo inserito")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(goals, id: \.self) { goal in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(GMColors.brand).frame(width: 5, height: 5)
                        Text(goal).font(.subheadline)
                    }
                }
            }
        }
        .padding(GMSpacing.large)
    }

    private var sectionDivider: some View {
        Divider().padding(.horizontal, GMSpacing.large)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.caption2.bold()).foregroundStyle(GMColors.brand)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func overviewMetric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.78)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pathRow(
        title: String,
        subtitle: String?,
        active: Bool,
        destination: ClientArea
    ) -> some View {
        Button { selectedArea = destination } label: {
            HStack(spacing: GMSpacing.medium) {
                Image(systemName: active ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(active ? GMColors.success : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Spacer()
                        Text(active ? "Attivo" : "No")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(active ? GMColors.success : .secondary)
                    }
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func trendMetric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
