import SwiftUI

enum HomeAppointmentsPresentation {
    static let maximumVisible = 3

    static func visibleCount(total: Int) -> Int {
        min(max(0, total), maximumVisible)
    }

    static func showsViewAll(total: Int) -> Bool {
        total > maximumVisible
    }
}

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

    func complete(_ task: AgendaTask) async {
        do {
            try await GymManagerRepository.shared.setAgendaTask(task, completed: true)
            await load()
        } catch {
            self.error = AppError.userFacing(error, fallback: "Completamento non riuscito.").localizedDescription
        }
    }

    func save(existing: AgendaTask, draft: AgendaDraft) async throws {
        let payload = AgendaTaskPayload(
            trainerID: nil,
            clientID: draft.clientID,
            title: draft.title,
            content: draft.description,
            taskDate: draft.date.map(GMDate.dateKey),
            taskTime: draft.time.map(Self.timeKey),
            priority: draft.priority
        )
        _ = try await GymManagerRepository.shared.updateAgendaTask(id: existing.id, payload: payload)
        await load()
    }

    private static func timeKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

struct TrainerHomeView: View {
    let user: GMUser
    @Binding var selectedTab: TrainerTab
    @StateObject private var model = TrainerHomeViewModel()
    @State private var editingTask: AgendaTask?

    private var scheduledAppointments: [Appointment] {
        model.snapshot?.appointmentsToday.filter { $0.status == .scheduled } ?? []
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(GMColors.brand)
                        Text("Ciao, \(user.displayName)").font(GMTypography.pageTitle)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 2, trailing: 0))
                }

                if model.isLoading && model.snapshot == nil {
                    GMLoadingView().listRowBackground(Color.clear)
                } else if let error = model.error, model.snapshot == nil {
                    GMErrorView(message: error) { reload() }.listRowBackground(Color.clear)
                } else if let snapshot = model.snapshot {
                    Section {
                        if scheduledAppointments.isEmpty {
                            Label("Nessun appuntamento oggi", systemImage: "calendar.badge.checkmark")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 7)
                        } else {
                            ForEach(scheduledAppointments.prefix(HomeAppointmentsPresentation.maximumVisible)) { appointment in
                                appointmentLink(appointment)
                            }

                            if HomeAppointmentsPresentation.showsViewAll(total: scheduledAppointments.count) {
                                Button {
                                    selectedTab = .calendar
                                } label: {
                                    HStack {
                                        Text("Vedi tutti").font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Image(systemName: "arrow.right")
                                    }
                                    .foregroundStyle(GMColors.brand)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } header: {
                        HStack {
                            Text("APPUNTAMENTI DI OGGI")
                            Spacer()
                            Text("\(scheduledAppointments.count)")
                                .font(.caption.bold())
                                .foregroundStyle(GMColors.brand)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(GMColors.brand.opacity(0.10))
                                .clipShape(Capsule())
                        }
                    }

                    Section {
                        if snapshot.openTasks.isEmpty {
                            GMCard { Text("Nessuna attività aperta").foregroundStyle(.secondary) }
                                .listRowBackground(Color.clear)
                        } else {
                            ForEach(snapshot.openTasks) { task in
                                HomeAgendaTaskRow(task: task)
                                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                        Button {
                                            Task { await model.complete(task) }
                                        } label: {
                                            Label("Completa", systemImage: "checkmark")
                                        }
                                        .tint(GMColors.success)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button { editingTask = task } label: {
                                            Label("Modifica", systemImage: "pencil")
                                        }
                                        .tint(GMColors.info)
                                    }
                            }
                        }
                    } header: {
                        Text("PROSSIME ATTIVITÀ")
                    }

                    Section {
                        NavigationLink { PaymentsView() } label: {
                            PaymentSummaryCard(subscriptions: snapshot.subscriptions)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else {
                    GMEmptyState(symbol: "rectangle.stack", title: "Home vuota", message: "Trascina verso il basso per aggiornare.")
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(GMColors.canvas)
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                        Text("\(model.snapshot?.activeClients ?? 0)").font(.subheadline.bold())
                    }
                    .foregroundStyle(GMColors.brand)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(GMColors.brand.opacity(0.09))
                    .clipShape(Capsule())
                    .accessibilityLabel("\(model.snapshot?.activeClients ?? 0) clienti attivi")
                }
            }
            .refreshable { await model.load() }
            .task { if model.snapshot == nil { await model.load() } }
            .sheet(item: $editingTask) { task in
                AgendaFormSheet(clients: model.snapshot?.clients ?? [], existing: task) { draft in
                    try await model.save(existing: task, draft: draft)
                }
            }
        }
    }

    @ViewBuilder
    private func appointmentLink(_ appointment: Appointment) -> some View {
        if appointment.appointmentType == .training, appointment.workoutPlanID != nil {
            NavigationLink {
                AppointmentWorkoutFlowView(appointment: appointment, user: user)
            } label: {
                HomeAppointmentRow(appointment: appointment)
            }
        } else {
            NavigationLink {
                HomeAppointmentSummaryView(appointment: appointment)
            } label: {
                HomeAppointmentRow(appointment: appointment)
            }
        }
    }

    private func reload() { Task { await model.load() } }
}

private struct HomeAppointmentRow: View {
    let appointment: Appointment

    var body: some View {
        HStack(spacing: GMSpacing.medium) {
            Text(GMDate.displayTime(appointment.startsAt))
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(GMColors.brand)
                .frame(width: 48, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(appointment.clientName).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                HStack(spacing: 4) {
                    Text(appointmentSummary)
                    Text("·")
                    Text(GMFormat.duration(start: appointment.startDate, end: appointment.endDate))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer()
            Image(systemName: appointment.appointmentType == .training ? "dumbbell.fill" : "calendar")
                .font(.subheadline)
                .foregroundStyle(appointment.appointmentType == .training ? GMColors.brand : Color.secondary)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private var appointmentSummary: String {
        let session = appointment.title
            .replacingOccurrences(of: "Allenamento —", with: "")
            .replacingOccurrences(of: "Allenamento -", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if appointment.appointmentType == .training, !session.isEmpty {
            return "Allenamento · \(session)"
        }
        return appointment.appointmentType.label
    }
}

private struct HomeAppointmentSummaryView: View {
    let appointment: Appointment
    var body: some View {
        List {
            LabeledContent("Cliente", value: appointment.clientName)
            LabeledContent("Inizio", value: appointment.startDate?.formatted(date: .abbreviated, time: .shortened) ?? appointment.startsAt)
            LabeledContent("Durata", value: GMFormat.duration(start: appointment.startDate, end: appointment.endDate))
            LabeledContent("Tipo", value: appointment.appointmentType.label)
            if let notes = appointment.notes, !notes.isEmpty { Section("Note") { Text(notes) } }
        }
        .navigationTitle("Appuntamento")
        .navigationBarTitleDisplayMode(.inline)
        .gmPageBackground()
    }
}

private struct HomeAgendaTaskRow: View {
    let task: AgendaTask

    var body: some View {
        HStack(alignment: .top, spacing: GMSpacing.medium) {
            Circle().fill(priorityColor).frame(width: 9, height: 9).padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.displayTitle).font(.subheadline.weight(.semibold))
                if task.content != task.displayTitle {
                    Text(task.content).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 5) {
                    Text(task.taskDate.map(GMDate.displayDate) ?? "Senza data")
                    if let client = task.client { Text("· \(client.fullName)").foregroundStyle(GMColors.brand) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            GMBadge(text: task.normalizedPriority.label, tint: priorityColor)
        }
        .padding(.vertical, 5)
    }

    private var priorityColor: Color {
        switch task.normalizedPriority {
        case .high: GMColors.brand
        case .normal: GMColors.warning
        case .low: GMColors.success
        }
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
