import SwiftUI

enum CalendarDisplayMode: String, CaseIterable, Hashable, Identifiable {
    case day = "Giorno"
    case week = "Settimana"
    case month = "Mese"
    var id: Self { self }
}

@MainActor
final class CalendarViewModel: ObservableObject {
    @Published var appointments: [Appointment] = []
    @Published var clients: [Client] = []
    @Published var trainer: TrainerRow?
    @Published var isLoading = false
    @Published var error: String?

    func prepare(userID: UUID, date: Date, mode: CalendarDisplayMode) async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            async let trainerRow = GymManagerRepository.shared.trainer(for: userID)
            async let clientRows = GymManagerRepository.shared.clients()
            let range = Self.range(for: date, mode: mode)
            async let appointmentRows = GymManagerRepository.shared.appointments(from: range.start, to: range.end)
            let result = try await (trainerRow, clientRows, appointmentRows)
            trainer = result.0
            clients = result.1
            appointments = result.2
        } catch {
            self.error = AppError.userFacing(error, fallback: "Impossibile caricare gli appuntamenti.").localizedDescription
        }
    }

    func save(existing: Appointment?, draft: AppointmentDraft) async throws {
        guard let trainer else { throw AppError.validation("Profilo Trainer non disponibile.") }
        let payload = AppointmentPayload(
            trainerID: existing == nil ? trainer.id : nil,
            clientID: draft.clientID,
            title: draft.title,
            appointmentType: draft.type,
            startsAt: GMDate.timestamp(draft.start),
            endsAt: GMDate.timestamp(draft.end),
            status: existing?.status ?? .scheduled,
            location: draft.location.isEmpty ? nil : draft.location,
            notes: draft.notes.isEmpty ? nil : draft.notes,
            clientVisible: true
        )
        if let existing {
            _ = try await GymManagerRepository.shared.updateAppointment(id: existing.id, payload: payload)
        } else {
            _ = try await GymManagerRepository.shared.createAppointment(payload)
        }
    }

    func delete(_ appointment: Appointment) async throws {
        try await GymManagerRepository.shared.deleteAppointment(appointment)
    }

    static func range(for date: Date, mode: CalendarDisplayMode) -> DateInterval {
        switch mode {
        case .day:
            return DateInterval(start: GMDate.startOfDay(date), end: GMDate.endOfDay(date))
        case .week:
            let start = GMDate.startOfWeek(date)
            return DateInterval(start: start, end: GMDate.calendar.date(byAdding: .day, value: 7, to: start) ?? date)
        case .month:
            return GMDate.calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: GMDate.startOfDay(date), duration: 86_400)
        }
    }
}

struct AppointmentDraft {
    let clientID: UUID
    let title: String
    let type: AppointmentType
    let start: Date
    let end: Date
    let location: String
    let notes: String
}

struct CalendarView: View {
    let user: GMUser
    @StateObject private var model = CalendarViewModel()
    @State private var mode: CalendarDisplayMode = .day
    @State private var selectedDate = Date()
    @State private var showingCreate = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Vista calendario", selection: $mode) {
                    ForEach(CalendarDisplayMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, GMSpacing.large)
                .padding(.top, GMSpacing.small)

                navigationBar

                if model.isLoading && model.appointments.isEmpty {
                    GMLoadingView()
                } else if let error = model.error, model.appointments.isEmpty {
                    GMErrorView(message: error) { reload() }
                } else {
                    calendarContent
                }
            }
            .background(GMColors.canvas)
            .navigationTitle("Calendario")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingCreate = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Nuovo appuntamento")
                }
            }
            .sheet(isPresented: $showingCreate) {
                AppointmentFormSheet(clients: model.clients, existing: nil, initialDate: selectedDate) { draft in
                    try await model.save(existing: nil, draft: draft)
                    await model.prepare(userID: user.id, date: selectedDate, mode: mode)
                }
            }
            .task { await model.prepare(userID: user.id, date: selectedDate, mode: mode) }
            .onChange(of: mode) { _, _ in reload() }
        }
    }

    private var navigationBar: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
            Spacer()
            Button(mode == .day ? "Oggi" : mode == .week ? "Questa settimana" : "Questo mese") {
                selectedDate = Date(); reload()
            }
            .font(.subheadline.weight(.semibold))
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
        }
        .padding(.horizontal, GMSpacing.small)
    }

    @ViewBuilder
    private var calendarContent: some View {
        switch mode {
        case .day:
            appointmentList(for: selectedDate, title: selectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        case .week:
            List {
                ForEach(0..<7, id: \.self) { offset in
                    let day = GMDate.calendar.date(byAdding: .day, value: offset, to: GMDate.startOfWeek(selectedDate)) ?? selectedDate
                    Section(day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))) {
                        appointmentRows(for: day)
                    }
                }
            }
            .gmPageBackground().refreshable { await model.prepare(userID: user.id, date: selectedDate, mode: mode) }
        case .month:
            ScrollView {
                VStack(spacing: GMSpacing.large) {
                    DatePicker("Giorno", selection: $selectedDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(GMColors.brand)
                        .padding().background(Color(uiColor: .systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: GMRadius.card))
                    VStack(alignment: .leading, spacing: GMSpacing.small) {
                        GMSectionHeader(title: selectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        let rows = appointments(on: selectedDate)
                        if rows.isEmpty {
                            Text("Nessun appuntamento").foregroundStyle(.secondary).padding(.vertical)
                        } else {
                            ForEach(rows) { appointmentLink($0) }
                        }
                    }
                }
                .padding(GMSpacing.large)
            }
            .refreshable { await model.prepare(userID: user.id, date: selectedDate, mode: mode) }
        }
    }

    private func appointmentList(for day: Date, title: String) -> some View {
        List {
            Section(title) { appointmentRows(for: day) }
        }
        .gmPageBackground()
        .refreshable { await model.prepare(userID: user.id, date: selectedDate, mode: mode) }
    }

    @ViewBuilder
    private func appointmentRows(for day: Date) -> some View {
        let rows = appointments(on: day)
        if rows.isEmpty {
            Text("Nessun appuntamento").foregroundStyle(.secondary)
        } else {
            ForEach(rows) { appointmentLink($0) }
        }
    }

    @ViewBuilder
    private func appointmentLink(_ appointment: Appointment) -> some View {
        if appointment.appointmentType == .training, appointment.workoutPlanID != nil {
            NavigationLink {
                AppointmentWorkoutFlowView(appointment: appointment, user: user)
            } label: {
                AppointmentRow(appointment: appointment)
            }
        } else {
            NavigationLink {
                AppointmentDetailView(appointment: appointment, clients: model.clients, model: model) {
                    await model.prepare(userID: user.id, date: selectedDate, mode: mode)
                }
            } label: {
                AppointmentRow(appointment: appointment)
            }
        }
    }

    private func appointments(on date: Date) -> [Appointment] {
        model.appointments.filter { appointment in
            guard let start = appointment.startDate else { return false }
            return GMDate.calendar.isDate(start, inSameDayAs: date)
        }
    }

    private func move(_ direction: Int) {
        let component: Calendar.Component = mode == .day ? .day : mode == .week ? .weekOfYear : .month
        selectedDate = GMDate.calendar.date(byAdding: component, value: direction, to: selectedDate) ?? selectedDate
        reload()
    }

    private func reload() { Task { await model.prepare(userID: user.id, date: selectedDate, mode: mode) } }
}

private struct AppointmentRow: View {
    let appointment: Appointment
    var body: some View {
        HStack(spacing: GMSpacing.medium) {
            RoundedRectangle(cornerRadius: 2).fill(GMColors.brand).frame(width: 4, height: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(GMDate.displayTime(appointment.startsAt)).font(.caption.weight(.bold)).foregroundStyle(GMColors.brand)
                Text(appointment.clientName).font(.headline)
                Text(appointment.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(GMFormat.duration(start: appointment.startDate, end: appointment.endDate)).font(.caption)
                if appointment.isGeneratedByPlan { Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct AppointmentDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let appointment: Appointment
    let clients: [Client]
    @ObservedObject var model: CalendarViewModel
    let changed: () async -> Void
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                LabeledContent("Cliente", value: appointment.clientName)
                LabeledContent("Inizio", value: appointment.startDate?.formatted(date: .abbreviated, time: .shortened) ?? appointment.startsAt)
                LabeledContent("Durata", value: GMFormat.duration(start: appointment.startDate, end: appointment.endDate))
                LabeledContent("Tipo", value: appointment.appointmentType.label)
                LabeledContent("Stato", value: appointment.status.label)
            }
            if let location = appointment.location, !location.isEmpty { Section("Luogo") { Text(location) } }
            if let notes = appointment.notes, !notes.isEmpty { Section("Note") { Text(notes) } }
            if appointment.isGeneratedByPlan {
                Section { Label("Generato automaticamente dal piano: modifica e cancellazione sono disponibili dal Desktop.", systemImage: "lock") }
            } else {
                Section {
                    Button("Modifica") { editing = true }
                    Button("Elimina appuntamento", role: .destructive) { confirmDelete = true }
                }
            }
            if let error { Section { Text(error).foregroundStyle(GMColors.brand) } }
        }
        .navigationTitle("Appuntamento")
        .sheet(isPresented: $editing) {
            AppointmentFormSheet(clients: clients, existing: appointment, initialDate: appointment.startDate ?? Date()) { draft in
                try await model.save(existing: appointment, draft: draft)
                await changed()
            }
        }
        .confirmationDialog("Eliminare l’appuntamento?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) {
                Task {
                    do { try await model.delete(appointment); await changed(); dismiss() }
                    catch { self.error = AppError.userFacing(error, fallback: "Eliminazione non riuscita.").localizedDescription }
                }
            }
        }
    }
}

private struct AppointmentFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let clients: [Client]
    let existing: Appointment?
    let save: (AppointmentDraft) async throws -> Void
    @State private var clientID: UUID?
    @State private var title: String
    @State private var type: AppointmentType
    @State private var start: Date
    @State private var duration: Int
    @State private var location: String
    @State private var notes: String
    @State private var isSaving = false
    @State private var error: String?

    init(clients: [Client], existing: Appointment?, initialDate: Date, save: @escaping (AppointmentDraft) async throws -> Void) {
        self.clients = clients
        self.existing = existing
        self.save = save
        _clientID = State(initialValue: existing?.clientID)
        _title = State(initialValue: existing?.title ?? "Allenamento")
        _type = State(initialValue: existing?.appointmentType ?? .training)
        let defaultStart = existing?.startDate ?? GMDate.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: initialDate) ?? initialDate
        _start = State(initialValue: defaultStart)
        let minutes = Int((existing?.endDate?.timeIntervalSince(defaultStart) ?? 3_600) / 60)
        _duration = State(initialValue: max(15, minutes))
        _location = State(initialValue: existing?.location ?? "")
        _notes = State(initialValue: existing?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Dettagli") {
                    Picker("Cliente", selection: $clientID) {
                        Text("Seleziona…").tag(nil as UUID?)
                        ForEach(clients) { Text($0.fullName).tag($0.id as UUID?) }
                    }
                    TextField("Titolo", text: $title)
                    Picker("Tipo", selection: $type) { ForEach(AppointmentType.allCases, id: \.self) { Text($0.label).tag($0) } }
                }
                Section("Quando") {
                    DatePicker("Data e ora", selection: $start)
                    Stepper("Durata: \(duration) min", value: $duration, in: 15...240, step: 15)
                }
                Section("Informazioni opzionali") {
                    TextField("Luogo", text: $location)
                    TextField("Note", text: $notes, axis: .vertical).lineLimit(3...6)
                }
                if let error { Text(error).foregroundStyle(GMColors.brand) }
            }
            .navigationTitle(existing == nil ? "Nuovo appuntamento" : "Modifica appuntamento")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(isSaving ? "Salvataggio…" : "Salva") { submit() }.disabled(isSaving) }
            }
        }
    }

    private func submit() {
        guard let clientID else { error = "Seleziona un cliente."; return }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { error = "Inserisci un titolo."; return }
        let end = GMDate.calendar.date(byAdding: .minute, value: duration, to: start) ?? start
        let draft = AppointmentDraft(clientID: clientID, title: title, type: type, start: start, end: end, location: location, notes: notes)
        isSaving = true
        Task {
            do { try await save(draft); dismiss() }
            catch { self.error = AppError.userFacing(error, fallback: "Salvataggio non riuscito.").localizedDescription }
            isSaving = false
        }
    }
}
