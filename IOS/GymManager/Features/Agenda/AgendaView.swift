import SwiftUI

@MainActor
final class AgendaViewModel: ObservableObject {
    @Published var tasks: [AgendaTask] = []
    @Published var clients: [Client] = []
    @Published var trainer: TrainerRow?
    @Published var isLoading = false
    @Published var error: String?

    func prepare(userID: UUID) async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            async let taskRows = GymManagerRepository.shared.agendaTasks()
            async let clientRows = GymManagerRepository.shared.clients()
            async let trainerRow = GymManagerRepository.shared.trainer(for: userID)
            (tasks, clients, trainer) = try await (taskRows, clientRows, trainerRow)
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile caricare l’Agenda.").localizedDescription
        }
    }

    func save(existing: AgendaTask?, draft: AgendaDraft) async throws {
        guard let trainer else { throw AppError.validation("Profilo Trainer non disponibile.") }
        let payload = AgendaTaskPayload(
            trainerID: existing == nil ? trainer.id : nil,
            clientID: draft.clientID,
            title: draft.title,
            content: draft.description,
            taskDate: draft.date.map(GMDate.dateKey),
            taskTime: draft.time.map(Self.timeKey),
            priority: draft.priority
        )
        if let existing { _ = try await GymManagerRepository.shared.updateAgendaTask(id: existing.id, payload: payload) }
        else { _ = try await GymManagerRepository.shared.createAgendaTask(payload) }
    }

    func toggle(_ task: AgendaTask) async {
        let previous = tasks
        if let index = tasks.firstIndex(where: { $0.id == task.id }) { tasks.remove(at: index) }
        do {
            try await GymManagerRepository.shared.setAgendaTask(task, completed: !task.isCompleted)
            tasks = try await GymManagerRepository.shared.agendaTasks()
        } catch {
            tasks = previous
            self.error = AppError.userFacing(error, fallback: "Aggiornamento non riuscito.").localizedDescription
        }
    }

    func delete(_ task: AgendaTask) async throws {
        try await GymManagerRepository.shared.deleteAgendaTask(task)
    }

    private static func timeKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

struct AgendaDraft {
    let title: String
    let description: String
    let date: Date?
    let time: Date?
    let priority: AgendaPriority
    let clientID: UUID?
}

struct AgendaView: View {
    let user: GMUser
    @StateObject private var model = AgendaViewModel()
    @State private var showingCreate = false
    @State private var editingTask: AgendaTask?
    @State private var showCompleted = false

    private var openTasks: [AgendaTask] { model.tasks.filter { !$0.isCompleted } }

    var body: some View {
        NavigationStack {
            List {
                if model.isLoading && model.tasks.isEmpty {
                    GMLoadingView()
                } else if let error = model.error, model.tasks.isEmpty {
                    GMErrorView(message: error) { reload() }
                } else {
                    taskSection("Priorità alta", priority: .high)
                    taskSection("Priorità media", priority: .normal)
                    taskSection("Priorità bassa", priority: .low)
                    let completed = model.tasks.filter(\.isCompleted)
                    if !completed.isEmpty {
                        Section {
                            DisclosureGroup("Completate (\(completed.count))", isExpanded: $showCompleted) {
                                ForEach(completed) { taskRow($0) }
                            }
                        }
                    }
                    if model.tasks.isEmpty {
                        GMEmptyState(symbol: "checklist", title: "Agenda vuota", message: "Aggiungi un’attività personale.")
                    }
                }
            }
            .navigationTitle("Agenda")
            .gmPageBackground()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingCreate = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Nuova attività")
                }
            }
            .refreshable { await model.prepare(userID: user.id) }
            .task { if model.tasks.isEmpty { await model.prepare(userID: user.id) } }
            .sheet(isPresented: $showingCreate) {
                AgendaFormSheet(clients: model.clients, existing: nil) { draft in
                    try await model.save(existing: nil, draft: draft)
                    await model.prepare(userID: user.id)
                }
            }
            .sheet(item: $editingTask) { task in
                AgendaFormSheet(clients: model.clients, existing: task) { draft in
                    try await model.save(existing: task, draft: draft)
                    await model.prepare(userID: user.id)
                }
            }
        }
    }

    @ViewBuilder
    private func taskSection(_ title: String, priority: AgendaPriority) -> some View {
        let rows = openTasks.filter { $0.normalizedPriority == priority }
        if !rows.isEmpty {
            Section(title) { ForEach(rows) { taskRow($0) } }
        }
    }

    private func taskRow(_ task: AgendaTask) -> some View {
        HStack(alignment: .top, spacing: GMSpacing.medium) {
            Button { Task { await model.toggle(task) } } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(task.isCompleted ? GMColors.success : priorityColor(task.normalizedPriority))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "Segna come aperta" : "Segna come completata")

            VStack(alignment: .leading, spacing: 5) {
                Text(task.displayTitle).font(.headline).strikethrough(task.isCompleted).opacity(task.isCompleted ? 0.55 : 1)
                if task.content != task.displayTitle { Text(task.content).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                HStack(spacing: GMSpacing.small) {
                    Label(task.taskDate.map(GMDate.displayDate) ?? "Senza data", systemImage: "calendar")
                    if let time = task.taskTime { Text(String(time.prefix(5))) }
                }
                .font(.caption).foregroundStyle(.secondary)
                if let client = task.client { Label(client.fullName, systemImage: "person").font(.caption).foregroundStyle(GMColors.brand) }
                if let tag = task.systemTag { GMBadge(text: tag.replacingOccurrences(of: "_", with: " "), tint: GMColors.warning) }
            }
            Spacer()
            if task.systemTag == nil {
                Menu {
                    Button("Modifica", systemImage: "pencil") { editingTask = task }
                    Button("Elimina", systemImage: "trash", role: .destructive) {
                        Task { try? await model.delete(task); await model.prepare(userID: user.id) }
                    }
                } label: { Image(systemName: "ellipsis").frame(width: 36, height: 36) }
            }
        }
        .padding(.vertical, 4)
    }

    private func priorityColor(_ priority: AgendaPriority) -> Color {
        switch priority { case .high: GMColors.brand; case .normal: GMColors.warning; case .low: GMColors.success }
    }

    private func reload() { Task { await model.prepare(userID: user.id) } }
}

private struct AgendaFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let clients: [Client]
    let existing: AgendaTask?
    let save: (AgendaDraft) async throws -> Void
    @State private var title: String
    @State private var description: String
    @State private var hasDate: Bool
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var time: Date
    @State private var priority: AgendaPriority
    @State private var clientID: UUID?
    @State private var isSaving = false
    @State private var error: String?

    init(clients: [Client], existing: AgendaTask?, save: @escaping (AgendaDraft) async throws -> Void) {
        self.clients = clients
        self.existing = existing
        self.save = save
        _title = State(initialValue: existing?.displayTitle ?? "")
        _description = State(initialValue: existing?.content ?? "")
        _hasDate = State(initialValue: existing?.taskDate != nil)
        _date = State(initialValue: existing?.taskDate.flatMap(GMDate.fromDateKey) ?? Date())
        _hasTime = State(initialValue: existing?.taskTime != nil)
        _time = State(initialValue: Self.timeDate(existing?.taskTime) ?? Date())
        _priority = State(initialValue: existing?.normalizedPriority ?? .normal)
        _clientID = State(initialValue: existing?.clientID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Attività") {
                    TextField("Titolo", text: $title)
                    TextField("Descrizione", text: $description, axis: .vertical).lineLimit(3...6)
                    Picker("Priorità", selection: $priority) { ForEach(AgendaPriority.allCases, id: \.self) { Text($0.label).tag($0) } }
                }
                Section("Cliente opzionale") {
                    Picker("Riferita a", selection: $clientID) {
                        Text("Nessun cliente").tag(nil as UUID?)
                        ForEach(clients) { Text($0.fullName).tag($0.id as UUID?) }
                    }
                }
                Section("Scadenza opzionale") {
                    Toggle("Aggiungi data", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Data", selection: $date, displayedComponents: .date)
                        Toggle("Aggiungi ora", isOn: $hasTime)
                        if hasTime { DatePicker("Ora", selection: $time, displayedComponents: .hourAndMinute) }
                    }
                }
                if let error { Text(error).foregroundStyle(GMColors.brand) }
            }
            .navigationTitle(existing == nil ? "Nuova attività" : "Modifica attività")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(isSaving ? "Salvataggio…" : "Salva") { submit() }.disabled(isSaving) }
            }
        }
    }

    private func submit() {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { error = "Inserisci un titolo."; return }
        isSaving = true
        let draft = AgendaDraft(
            title: clean,
            description: description.isEmpty ? clean : description,
            date: hasDate ? date : nil,
            time: hasDate && hasTime ? time : nil,
            priority: priority,
            clientID: clientID
        )
        Task {
            do { try await save(draft); dismiss() }
            catch { self.error = AppError.userFacing(error, fallback: "Salvataggio non riuscito.").localizedDescription }
            isSaving = false
        }
    }

    private static func timeDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "HH:mm:ss"
        return formatter.date(from: value)
    }
}
