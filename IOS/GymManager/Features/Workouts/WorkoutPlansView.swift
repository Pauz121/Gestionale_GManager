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
                ForEach(displayedDays) { day in
                    WorkoutDayDocumentSection(
                        day: day,
                        week: selectedWeek,
                        effectiveWeek: tree.plan.effectiveWeek,
                        allowsLoadEditing: tree.plan.planKind == "client_plan" && tree.plan.status == "active"
                    )
                }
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
    let effectiveWeek: Int
    let allowsLoadEditing: Bool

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
                    WorkoutExerciseView(
                        exercise: exercise,
                        week: week,
                        effectiveWeek: effectiveWeek,
                        allowsLoadEditing: allowsLoadEditing
                    )
                    .padding(GMSpacing.medium)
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
    let effectiveWeek: Int
    let allowsLoadEditing: Bool

    @State private var isPresentingLoadEditor = false
    @State private var optimisticLoad: Double?
    @State private var optimisticWeek: Int?
    @State private var isUpdatingLoad = false
    @State private var loadUpdateCount = 0

    private var progressionWeek: ProgressionWeek? { exercise.progression?.weeks?.first { $0.weekNumber == week } }

    private var prescription: String {
        let sets = progressionWeek?.setsText ?? exercise.sets.map(String.init) ?? "—"
        let repetitions = progressionWeek?.repetitionsText ?? exercise.repetitions ?? "—"
        let normalizedRepetitions = repetitions
            .replacingOccurrences(of: " x ", with: " × ")
            .replacingOccurrences(of: " - ", with: " – ")
        if progressionWeek != nil, normalizedRepetitions.contains("×") {
            return normalizedRepetitions
        }
        return "\(sets) × \(normalizedRepetitions)"
    }

    private var displayedLoad: Double? {
        let storedOverride = exercise.loadOverrides?
            .filter { $0.effectiveFromWeek <= week }
            .max { $0.effectiveFromWeek < $1.effectiveFromWeek }
        if let optimisticLoad, let optimisticWeek, optimisticWeek <= week,
           optimisticWeek >= (storedOverride?.effectiveFromWeek ?? 0) {
            return optimisticLoad
        }
        return storedOverride?.loadKg ?? exercise.loadKg
    }

    private var canEditLoad: Bool {
        allowsLoadEditing && week == effectiveWeek && exercise.loadKg != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: GMSpacing.medium) {
            HStack(alignment: .top) {
                Text(exercise.exercise?.name ?? "Esercizio").font(.headline)
                Spacer()
                if exercise.methodMode == "progression" { GMBadge(text: "Progressione", tint: GMColors.brand) }
            }

            if let progression = exercise.progression {
                Text(progression.name).font(.subheadline.weight(.semibold)).foregroundStyle(GMColors.brand)
            }

            Text(prescription)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(GMColors.ink)
                .minimumScaleFactor(0.72)
                .lineLimit(2)
                .accessibilityLabel("\(prescription) serie per ripetizioni")

            HStack(spacing: GMSpacing.small) {
                if let rest = exercise.restSeconds {
                    secondaryMetric(symbol: "timer", text: "\(rest)\" recupero")
                }
                if let rir = exercise.rir {
                    secondaryMetric(
                        symbol: "gauge.with.dots.needle.50percent",
                        text: "RIR \(rir.formatted(.number.precision(.fractionLength(0...1))))"
                    )
                }
            }

            loadSection

            if let current = progressionWeek, let notes = current.notes, !notes.isEmpty {
                Text(notes).font(.caption).foregroundStyle(.secondary)
            }
            if let progression = exercise.progression {
                if let cadence = progression.cadence, !cadence.isEmpty { LabeledContent("Cadenza", value: cadence).font(.caption) }
            }
            if let tempo = exercise.tempoOverride ?? exercise.exercise?.defaultTempo, !tempo.isEmpty { LabeledContent("Tempo", value: tempo).font(.caption) }
            if let notes = exercise.notes, !notes.isEmpty { Text(notes).font(.subheadline).foregroundStyle(.secondary) }
            if let libraryExerciseID = exercise.exercise?.id {
                WorkoutExerciseVideoButton(exerciseID: libraryExerciseID, legacyURL: exercise.exercise?.videoURL)
            } else if let rawURL = exercise.exercise?.videoURL,
                      let url = GymManagerRepository.safeHTTPSURL(rawURL) {
                Link(destination: url) { Label("Guarda video", systemImage: "play.rectangle.fill") }
                    .font(.subheadline.weight(.semibold))
            }
        }
        .sheet(isPresented: $isPresentingLoadEditor) {
            if let displayedLoad {
                WorkoutLoadEditorSheet(
                    exerciseName: exercise.exercise?.name ?? "Esercizio",
                    currentLoad: displayedLoad
                ) { newLoad in
                    try await saveLoad(newLoad)
                }
            }
        }
        .sensoryFeedback(.success, trigger: loadUpdateCount)
    }

    private var loadSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(exercise.methodMode == "progression" ? "CARICO OPERATIVO" : "CARICO")
                    .font(.caption2.bold()).foregroundStyle(.secondary)
                Spacer()
                if canEditLoad {
                    Button("Modifica") { isPresentingLoadEditor = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GMColors.brand)
                }
            }
            HStack(spacing: GMSpacing.small) {
                Text(displayedLoad.map { GMFormat.quantity($0, unit: "kg") } ?? "Non configurato")
                    .font(.title3.bold()).monospacedDigit()
                if isUpdatingLoad { ProgressView().controlSize(.small).tint(GMColors.brand) }
                Spacer()
                if loadUpdateCount > 0 {
                    Label("Aggiornato", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.semibold)).foregroundStyle(GMColors.success)
                } else if !canEditLoad {
                    Label(loadLockReason, systemImage: "lock.fill")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(GMSpacing.medium)
        .background(GMColors.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var loadLockReason: String {
        if exercise.loadKg == nil { return "Non impostato" }
        if !allowsLoadEditing { return "Sola lettura" }
        if week != effectiveWeek { return "Settimana storica" }
        return "Sola lettura"
    }

    private func secondaryMetric(symbol: String, text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(GMColors.canvas)
            .clipShape(Capsule())
    }

    @MainActor
    private func saveLoad(_ newLoad: Double) async throws {
        let previousLoad = optimisticLoad
        let previousWeek = optimisticWeek
        optimisticLoad = newLoad
        optimisticWeek = effectiveWeek
        isUpdatingLoad = true
        defer { isUpdatingLoad = false }

        do {
            let result = try await GymManagerRepository.shared.updateWorkoutExerciseLoad(
                exerciseID: exercise.id,
                loadKg: newLoad
            )
            optimisticLoad = result.loadKg
            optimisticWeek = result.effectiveFromWeek
            loadUpdateCount += 1
        } catch {
            optimisticLoad = previousLoad
            optimisticWeek = previousWeek
            throw AppError.userFacing(error, fallback: "Impossibile aggiornare il carico. Riprova.")
        }
    }
}

private struct WorkoutLoadEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exerciseName: String
    let currentLoad: Double
    let onSave: (Double) async throws -> Void

    @State private var input: String
    @State private var isSaving = false
    @State private var error: String?

    init(exerciseName: String, currentLoad: Double, onSave: @escaping (Double) async throws -> Void) {
        self.exerciseName = exerciseName
        self.currentLoad = currentLoad
        self.onSave = onSave
        _input = State(initialValue: Self.localizedNumber(currentLoad))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Esercizio", value: exerciseName)
                    LabeledContent("Carico attuale", value: GMFormat.quantity(currentLoad, unit: "kg"))
                }

                Section("Nuovo carico") {
                    HStack {
                        TextField("0", text: $input)
                            .keyboardType(.decimalPad)
                            .font(.title2.bold())
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Nuovo carico in chilogrammi")
                        Text("kg").foregroundStyle(.secondary)
                    }
                }

                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(GMColors.brand)
                    }
                }
            }
            .navigationTitle("Modifica carico")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiorna") { Task { await save() } }
                        .disabled(isSaving)
                }
            }
        }
        .presentationDetents([.medium])
    }

    @MainActor
    private func save() async {
        error = nil
        guard let value = GMFormat.workoutLoad(from: input) else {
            error = "Inserisci un carico valido compreso tra 0 e 10.000 kg."
            return
        }

        isSaving = true
        defer { isSaving = false }
        do {
            try await onSave(value)
            dismiss()
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile aggiornare il carico. Riprova.").localizedDescription
        }
    }

    private static func localizedNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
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
