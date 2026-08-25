import SwiftUI

enum ClientPlanBucket: String, CaseIterable, Identifiable {
    case active = "Attivo"
    case drafts = "Bozze"
    case history = "Storico"

    var id: Self { self }

    func includes(status: String) -> Bool {
        switch self {
        case .active: status == "active"
        case .drafts: status == "draft"
        case .history: status != "active" && status != "draft"
        }
    }
}

@MainActor
final class WorkoutPlansViewModel: ObservableObject {
    @Published var plans: [WorkoutPlan] = []
    @Published var isLoading = false
    @Published var error: String?

    func load(clientID: UUID) async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do { plans = try await GymManagerRepository.shared.workoutPlans(clientID: clientID) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare le schede.").localizedDescription }
    }
}

struct WorkoutPlansView: View {
    let client: Client
    @StateObject private var model = WorkoutPlansViewModel()
    @State private var bucket: ClientPlanBucket = .active
    @State private var selectedPlanID: UUID?

    private var visiblePlans: [WorkoutPlan] { model.plans.filter { bucket.includes(status: $0.status) } }
    private var selectedPlan: WorkoutPlan? { visiblePlans.first { $0.id == selectedPlanID } ?? visiblePlans.first }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Archivio allenamenti", selection: $bucket) {
                ForEach(ClientPlanBucket.allCases) { item in
                    Text("\(item.rawValue) \(count(for: item))").tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, GMSpacing.large)
            .padding(.vertical, GMSpacing.medium)

            Group {
                if model.isLoading && model.plans.isEmpty { GMLoadingView() }
                else if let error = model.error, model.plans.isEmpty { GMErrorView(message: error) { reload() } }
                else if let plan = selectedPlan {
                    ScrollView {
                        VStack(spacing: GMSpacing.large) {
                            if visiblePlans.count > 1 { planSelector }
                            WorkoutDocumentLoader(plan: plan).id(plan.id)
                        }
                        .padding(.horizontal, GMSpacing.medium)
                        .padding(.bottom, GMSpacing.xLarge)
                    }
                    .refreshable { await model.load(clientID: client.id) }
                } else {
                    GMEmptyState(
                        symbol: bucket == .active ? "dumbbell.fill" : "archivebox",
                        title: emptyTitle,
                        message: "Le schede vengono create e assegnate dal gestionale Desktop."
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(GMColors.canvas)
        .task { if model.plans.isEmpty { await model.load(clientID: client.id) } }
        .onChange(of: bucket) { _, _ in selectedPlanID = visiblePlans.first?.id }
        .onChange(of: model.plans.map(\.id)) { _, _ in ensureSelection() }
    }

    private var planSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: GMSpacing.small) {
                ForEach(visiblePlans) { plan in
                    Button { selectedPlanID = plan.id } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plan.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(plan.status == "active" ? "Settimana \(plan.effectiveWeek)" : plan.status.capitalized)
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(plan.id == selectedPlan?.id ? GMColors.brand.opacity(0.10) : Color(uiColor: .systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).stroke(plan.id == selectedPlan?.id ? GMColors.brand : GMColors.line) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyTitle: String {
        switch bucket {
        case .active: "Nessun piano attivo"
        case .drafts: "Nessuna bozza"
        case .history: "Storico vuoto"
        }
    }

    private func count(for item: ClientPlanBucket) -> Int { model.plans.filter { item.includes(status: $0.status) }.count }
    private func ensureSelection() {
        if !visiblePlans.contains(where: { $0.id == selectedPlanID }) { selectedPlanID = visiblePlans.first?.id }
    }
    private func reload() { Task { await model.load(clientID: client.id) } }
}

@MainActor
private final class WorkoutDocumentViewModel: ObservableObject {
    @Published var tree: WorkoutTree?
    @Published var isLoading = false
    @Published var error: String?

    func load(plan: WorkoutPlan) async {
        isLoading = true; error = nil
        defer { isLoading = false }
        do { tree = try await GymManagerRepository.shared.workoutTree(plan: plan) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile aprire la scheda.").localizedDescription }
    }
}

private struct WorkoutDocumentLoader: View {
    let plan: WorkoutPlan
    @StateObject private var model = WorkoutDocumentViewModel()
    @State private var selectedWeek: Int

    init(plan: WorkoutPlan) {
        self.plan = plan
        _selectedWeek = State(initialValue: plan.effectiveWeek)
    }

    var body: some View {
        GMAsyncContent(value: model.tree, isLoading: model.isLoading, error: model.error) {
            Task { await model.load(plan: plan) }
        } content: { tree in
            WorkoutDocumentView(tree: tree, selectedWeek: $selectedWeek)
        } empty: {
            GMEmptyState(symbol: "dumbbell", title: "Scheda vuota", message: "Non sono presenti sessioni.")
        }
        .task { await model.load(plan: plan) }
    }
}

struct WorkoutDocumentView: View {
    let tree: WorkoutTree
    @Binding var selectedWeek: Int
    var filteredDayID: UUID? = nil

    private var displayedDays: [WorkoutDayDetail] {
        guard let filteredDayID else { return tree.days }
        return tree.days.filter { $0.id == filteredDayID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: GMSpacing.large) {
            documentHeader
            if displayedDays.isEmpty {
                GMEmptyState(symbol: "dumbbell", title: "Sessione non trovata", message: "Apri il piano completo del cliente per consultare tutte le sessioni.")
            } else {
                ForEach(displayedDays) { day in WorkoutDayDocumentSection(day: day, week: selectedWeek) }
            }
        }
        .padding(GMSpacing.large)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: GMRadius.card))
        .shadow(color: Color.black.opacity(0.07), radius: 14, y: 6)
    }

    private var documentHeader: some View {
        VStack(alignment: .leading, spacing: GMSpacing.medium) {
            HStack(spacing: GMSpacing.small) {
                Image("GymManagerLogo").resizable().scaledToFit().frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text("GYMMANAGER").font(.caption.bold())
                    Text("SCHEDA DI ALLENAMENTO").font(.caption2).foregroundStyle(GMColors.brand)
                }
                Spacer()
                GMBadge(text: tree.plan.status.uppercased(), tint: tree.plan.status == "active" ? GMColors.success : GMColors.warning)
            }
            Rectangle().fill(GMColors.brand).frame(height: 2)
            Text(tree.plan.title).font(.title2.bold())
            if let description = tree.plan.description, !description.isEmpty {
                Text(description).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                documentMeta("STATO", tree.plan.status.capitalized)
                documentMeta("SETTIMANA", "\(selectedWeek) di \(tree.plan.durationWeeks ?? 1)")
            }
            if let duration = tree.plan.durationWeeks, duration > 1 {
                Picker("Settimana", selection: $selectedWeek) {
                    ForEach(1...duration, id: \.self) { Text("Settimana \($0)").tag($0) }
                }
                .pickerStyle(.menu)
            }
        }
    }

    private func documentMeta(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10).background(GMColors.canvas).clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

private struct WorkoutDayDocumentSection: View {
    let day: WorkoutDayDetail
    let week: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("SESSIONE \(day.day.dayOrder + 1)").font(.caption2.bold()).foregroundStyle(GMColors.brand)
                Text(day.day.name).font(GMTypography.sectionTitle)
                if let notes = day.day.notes, !notes.isEmpty { Text(notes).font(.subheadline).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GMSpacing.medium)
            .background(GMColors.brand.opacity(0.055))

            if day.exercises.isEmpty {
                Text("Nessun esercizio").foregroundStyle(.secondary).padding(GMSpacing.medium)
            } else {
                ForEach(day.exercises) { exercise in
                    WorkoutExerciseView(exercise: exercise, week: week).padding(GMSpacing.medium)
                    if exercise.id != day.exercises.last?.id { Divider() }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(GMColors.line) }
    }
}

private struct WorkoutExerciseView: View {
    let exercise: WorkoutExercise
    let week: Int
    private var progressionWeek: ProgressionWeek? { exercise.progression?.weeks?.first { $0.weekNumber == week } }

    var body: some View {
        VStack(alignment: .leading, spacing: GMSpacing.small) {
            HStack(alignment: .top) {
                Text(exercise.exercise?.name ?? "Esercizio").font(.headline)
                Spacer()
                if exercise.methodMode == "progression" { GMBadge(text: "Progressione", tint: GMColors.brand) }
            }
            if let progression = exercise.progression {
                Text(progression.name).font(.subheadline.weight(.semibold)).foregroundStyle(GMColors.brand)
                if let current = progressionWeek {
                    HStack { parameter("Serie", current.setsText ?? "—"); parameter("Ripetizioni", current.repetitionsText ?? "—") }
                    if let notes = current.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
                }
                if let cadence = progression.cadence, !cadence.isEmpty { LabeledContent("Cadenza", value: cadence).font(.caption) }
            } else {
                HStack { parameter("Serie", exercise.sets.map(String.init) ?? "—"); parameter("Ripetizioni", exercise.repetitions ?? "—") }
            }
            HStack {
                parameter("Recupero", exercise.restSeconds.map { "\($0) sec" } ?? "—")
                parameter("RIR", exercise.rir.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "—")
                parameter("Carico", exercise.loadKg.map { GMFormat.quantity($0, unit: "kg") } ?? "—")
            }
            if let tempo = exercise.tempoOverride ?? exercise.exercise?.defaultTempo, !tempo.isEmpty { LabeledContent("Tempo", value: tempo).font(.caption) }
            if let notes = exercise.notes, !notes.isEmpty { Text(notes).font(.subheadline).foregroundStyle(.secondary) }
            if let rawURL = exercise.exercise?.videoURL, let url = URL(string: rawURL) {
                Link(destination: url) { Label("Apri video", systemImage: "play.rectangle.fill") }.font(.subheadline.weight(.semibold))
            }
        }
    }

    private func parameter(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
private final class AppointmentWorkoutFlowModel: ObservableObject {
    @Published var context: AppointmentWorkoutContext?
    @Published var isLoading = false
    @Published var error: String?

    func load(appointment: Appointment) async {
        isLoading = true; error = nil
        defer { isLoading = false }
        do { context = try await GymManagerRepository.shared.appointmentWorkoutContext(appointment) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile aprire l’allenamento previsto.").localizedDescription }
    }
}

struct AppointmentWorkoutFlowView: View {
    @Environment(\.dismiss) private var dismiss
    let appointment: Appointment
    let user: GMUser
    @StateObject private var model = AppointmentWorkoutFlowModel()
    @State private var showingSession = true
    @State private var selectedWeek = 1

    var body: some View {
        Group {
            if !showingSession, let context = model.context {
                ClientDetailView(client: context.client, user: user, initialArea: .workout)
            } else {
                ScrollView {
                    GMAsyncContent(value: model.context, isLoading: model.isLoading, error: model.error) {
                        Task { await model.load(appointment: appointment) }
                    } content: { context in
                        VStack(alignment: .leading, spacing: GMSpacing.medium) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(appointment.startDate?.formatted(date: .complete, time: .shortened) ?? appointment.startsAt)
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Text("Allenamento di \(context.client.fullName)").font(.title3.bold())
                            }
                            WorkoutDocumentView(tree: context.tree, selectedWeek: $selectedWeek, filteredDayID: context.workoutDayID)
                        }
                        .padding(GMSpacing.medium)
                    } empty: {
                        GMEmptyState(symbol: "dumbbell", title: "Allenamento non disponibile", message: "Apri il profilo cliente per consultare il piano completo.")
                    }
                }
                .background(GMColors.canvas)
            }
        }
        .navigationBarBackButtonHidden(showingSession)
        .navigationTitle(showingSession ? "Sessione di oggi" : appointment.clientName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showingSession {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if model.context == nil { dismiss() }
                        else { showingSession = false }
                    } label: {
                        Label(model.context == nil ? "Indietro" : "Cliente", systemImage: "chevron.left")
                    }
                }
            }
        }
        .task {
            await model.load(appointment: appointment)
            selectedWeek = model.context?.tree.plan.effectiveWeek ?? 1
        }
    }
}
