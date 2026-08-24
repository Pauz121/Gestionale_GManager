import SwiftUI

@MainActor
final class WorkoutPlansViewModel: ObservableObject {
    @Published var plans: [WorkoutPlan] = []
    @Published var isLoading = false
    @Published var error: String?
    func load(clientID: UUID) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do { plans = try await GymManagerRepository.shared.workoutPlans(clientID: clientID) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare le schede.").localizedDescription }
    }
}

struct WorkoutPlansView: View {
    let client: Client
    @StateObject private var model = WorkoutPlansViewModel()

    var body: some View {
        List {
            if model.isLoading && model.plans.isEmpty { GMLoadingView() }
            else if let error = model.error { GMErrorView(message: error) { Task { await model.load(clientID: client.id) } } }
            else if model.plans.isEmpty { GMEmptyState(symbol: "dumbbell", title: "Nessuna scheda", message: "Le schede vengono create dal gestionale Desktop.") }
            else {
                planSection("Piano attivo", rows: model.plans.filter { $0.status == "active" })
                planSection("Bozze", rows: model.plans.filter { $0.status == "draft" })
                planSection("Storico", rows: model.plans.filter { $0.status != "active" && $0.status != "draft" })
            }
        }
        .gmPageBackground()
        .refreshable { await model.load(clientID: client.id) }
        .task { await model.load(clientID: client.id) }
    }

    @ViewBuilder
    private func planSection(_ title: String, rows: [WorkoutPlan]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { plan in
                    NavigationLink { WorkoutDetailView(plan: plan) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(plan.title).font(.headline); Spacer(); GMBadge(text: plan.status, tint: plan.status == "active" ? GMColors.success : GMColors.warning) }
                            if plan.status == "active" { Text("Settimana \(plan.effectiveWeek) di \(plan.durationWeeks ?? 1)").font(.subheadline).foregroundStyle(GMColors.brand) }
                            if let description = plan.description { Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }
}

@MainActor
private final class WorkoutDetailViewModel: ObservableObject {
    @Published var tree: WorkoutTree?
    @Published var isLoading = false
    @Published var error: String?
    func load(plan: WorkoutPlan) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do { tree = try await GymManagerRepository.shared.workoutTree(plan: plan) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile aprire la scheda.").localizedDescription }
    }
}

private struct WorkoutDetailView: View {
    let plan: WorkoutPlan
    @StateObject private var model = WorkoutDetailViewModel()
    @State private var selectedWeek: Int

    init(plan: WorkoutPlan) {
        self.plan = plan
        _selectedWeek = State(initialValue: plan.effectiveWeek)
    }

    var body: some View {
        ScrollView {
            GMAsyncContent(value: model.tree, isLoading: model.isLoading, error: model.error) {
                Task { await model.load(plan: plan) }
            } content: { tree in
                VStack(spacing: GMSpacing.large) {
                    GMCard {
                        Text(tree.plan.title).font(GMTypography.sectionTitle)
                        if let description = tree.plan.description, !description.isEmpty { Text(description).foregroundStyle(.secondary).padding(.top, 4) }
                        if let duration = tree.plan.durationWeeks, duration > 1 {
                            Picker("Settimana", selection: $selectedWeek) {
                                ForEach(1...duration, id: \.self) { Text("Settimana \($0)").tag($0) }
                            }
                            .pickerStyle(.menu).padding(.top, 6)
                        }
                    }
                    ForEach(tree.days) { day in
                        GMCard {
                            Text(day.day.name).font(GMTypography.sectionTitle)
                            if let notes = day.day.notes, !notes.isEmpty { Text(notes).font(.subheadline).foregroundStyle(.secondary) }
                            Divider().padding(.vertical, 5)
                            if day.exercises.isEmpty { Text("Nessun esercizio").foregroundStyle(.secondary) }
                            ForEach(day.exercises) { exercise in
                                WorkoutExerciseView(exercise: exercise, week: selectedWeek)
                                if exercise.id != day.exercises.last?.id { Divider().padding(.vertical, 6) }
                            }
                        }
                    }
                }
                .padding(GMSpacing.large)
            } empty: {
                GMEmptyState(symbol: "dumbbell", title: "Scheda vuota", message: "Non sono presenti sessioni.")
            }
        }
        .background(GMColors.canvas)
        .navigationTitle("Scheda")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(plan: plan) }
    }
}

private struct WorkoutExerciseView: View {
    let exercise: WorkoutExercise
    let week: Int

    private var progressionWeek: ProgressionWeek? {
        exercise.progression?.weeks?.first { $0.weekNumber == week }
    }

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
        VStack(alignment: .leading, spacing: 2) { Text(label.uppercased()).font(.caption2).foregroundStyle(.secondary); Text(value).font(.subheadline.weight(.semibold)) }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
