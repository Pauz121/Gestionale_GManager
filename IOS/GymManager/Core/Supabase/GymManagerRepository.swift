import Combine
import Foundation
import Supabase

@MainActor
final class GymManagerRepository: ObservableObject {
    static let shared = GymManagerRepository()
    static let maximumExerciseVideoBytes = 50 * 1_024 * 1_024

    private let client: SupabaseClient
    private var cachedTrainer: TrainerRow?

    init(client: SupabaseClient = SupabaseProvider.client) {
        self.client = client
    }

    func profile(for userID: UUID) async throws -> ProfileRow {
        try await client
            .from("profiles")
            .select()
            .eq("id", value: userID.uuidString)
            .single()
            .execute()
            .value
    }

    func trainer(for profileID: UUID, forceRefresh: Bool = false) async throws -> TrainerRow {
        if !forceRefresh, let cachedTrainer, cachedTrainer.profileID == profileID { return cachedTrainer }
        let row: TrainerRow = try await client
            .from("trainers")
            .select()
            .eq("profile_id", value: profileID.uuidString)
            .single()
            .execute()
            .value
        cachedTrainer = row
        return row
    }

    func clearSessionCache() {
        cachedTrainer = nil
    }

    func heartbeat(event: String) async {
        do {
            let _: HeartbeatResponse = try await client.functions.invoke(
                "session-heartbeat",
                options: FunctionInvokeOptions(body: HeartbeatPayload(event: event))
            )
        } catch {
            #if DEBUG
            print("Heartbeat non disponibile: \(error.localizedDescription)")
            #endif
        }
    }

    func clients(limit: Int = 100) async throws -> [Client] {
        try await client
            .from("clients")
            .select()
            .order("last_name", ascending: true)
            .order("first_name", ascending: true)
            .limit(limit)
            .execute()
            .value
    }

    func client(id: UUID) async throws -> Client {
        try await client
            .from("clients")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    func appointments(from: Date, to: Date, clientID: UUID? = nil, limit: Int = 250) async throws -> [Appointment] {
        if let clientID {
            return try await client
                .from("appointments")
                .select("*, client:clients(first_name,last_name)")
                .eq("client_id", value: clientID.uuidString)
                .gte("starts_at", value: GMDate.timestamp(from))
                .lt("starts_at", value: GMDate.timestamp(to))
                .order("starts_at", ascending: true)
                .limit(limit)
                .execute()
                .value
        }
        return try await client
            .from("appointments")
            .select("*, client:clients(first_name,last_name)")
            .gte("starts_at", value: GMDate.timestamp(from))
            .lt("starts_at", value: GMDate.timestamp(to))
            .order("starts_at", ascending: true)
            .limit(limit)
            .execute()
            .value
    }

    func createAppointment(_ payload: AppointmentPayload) async throws -> Appointment {
        try await client
            .from("appointments")
            .insert(payload)
            .select("*, client:clients(first_name,last_name)")
            .single()
            .execute()
            .value
    }

    func updateAppointment(id: UUID, payload: AppointmentPayload) async throws -> Appointment {
        try await client
            .from("appointments")
            .update(payload)
            .eq("id", value: id.uuidString)
            .select("*, client:clients(first_name,last_name)")
            .single()
            .execute()
            .value
    }

    func deleteAppointment(_ appointment: Appointment) async throws {
        guard !appointment.isGeneratedByPlan else {
            throw AppError.validation("Gli appuntamenti generati da un piano si gestiscono dal gestionale Desktop.")
        }
        try await client.from("appointments").delete().eq("id", value: appointment.id.uuidString).execute()
    }

    func agendaTasks(limit: Int = 200) async throws -> [AgendaTask] {
        let rows: [AgendaTask] = try await client
            .from("trainer_notes")
            .select("*, client:clients(first_name,last_name)")
            .eq("category", value: "agenda_task")
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        return rows.sorted(by: Self.agendaSort)
    }

    func createAgendaTask(_ payload: AgendaTaskPayload) async throws -> AgendaTask {
        try await client
            .from("trainer_notes")
            .insert(payload)
            .select("*, client:clients(first_name,last_name)")
            .single()
            .execute()
            .value
    }

    func updateAgendaTask(id: UUID, payload: AgendaTaskPayload) async throws -> AgendaTask {
        try await client
            .from("trainer_notes")
            .update(payload)
            .eq("id", value: id.uuidString)
            .select("*, client:clients(first_name,last_name)")
            .single()
            .execute()
            .value
    }

    func setAgendaTask(_ task: AgendaTask, completed: Bool) async throws {
        let payload = AgendaCompletionPayload(completedAt: completed ? GMDate.timestamp(Date()) : nil)
        try await client.from("trainer_notes").update(payload).eq("id", value: task.id.uuidString).execute()
    }

    func deleteAgendaTask(_ task: AgendaTask) async throws {
        try await client.from("trainer_notes").delete().eq("id", value: task.id.uuidString).execute()
    }

    func homeSnapshot() async throws -> TrainerHomeSnapshot {
        async let clientRows = clients(limit: 100)
        async let appointmentRows = appointments(from: GMDate.startOfDay(Date()), to: GMDate.endOfDay(Date()))
        async let taskRows = agendaTasks(limit: 40)
        async let subscriptionRows = subscriptions(limit: 100)
        let (clients, appointments, tasks, subscriptions) = try await (clientRows, appointmentRows, taskRows, subscriptionRows)
        return TrainerHomeSnapshot(
            activeClients: clients.filter { $0.status == .active }.count,
            clients: clients,
            appointmentsToday: appointments,
            openTasks: tasks.filter { !$0.isCompleted }.prefix(5).map { $0 },
            subscriptions: subscriptions
        )
    }

    func workoutPlans(clientID: UUID) async throws -> [WorkoutPlan] {
        try await client
            .from("workout_plans")
            .select()
            .eq("client_id", value: clientID.uuidString)
            .order("created_at", ascending: false)
            .limit(60)
            .execute()
            .value
    }

    func workoutPlan(id: UUID) async throws -> WorkoutPlan {
        try await client
            .from("workout_plans")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    func workoutTree(plan: WorkoutPlan) async throws -> WorkoutTree {
        let days: [WorkoutDay] = try await client
            .from("workout_days")
            .select()
            .eq("workout_plan_id", value: plan.id.uuidString)
            .order("day_order", ascending: true)
            .execute()
            .value
        guard !days.isEmpty else { return WorkoutTree(plan: plan, days: []) }
        let exercises: [WorkoutExercise] = try await client
            .from("workout_plan_exercises")
            .select("*, exercise:exercises(id,name,video_url,description,default_tempo), progression:workout_progressions(name,cadence,workout_progression_weeks(id,week_number,sets_text,repetitions_text,notes)), load_overrides:client_workout_load_overrides(id,load_kg,effective_from_week,created_at)")
            .in("workout_day_id", values: days.map { $0.id.uuidString })
            .order("exercise_order", ascending: true)
            .execute()
            .value
        return WorkoutTree(
            plan: plan,
            days: days.map { day in WorkoutDayDetail(day: day, exercises: exercises.filter { $0.workoutDayID == day.id }) }
        )
    }

    func appointmentWorkoutContext(_ appointment: Appointment) async throws -> AppointmentWorkoutContext {
        guard let planID = appointment.workoutPlanID else {
            throw AppError.validation("Questo appuntamento non è collegato a una scheda di allenamento.")
        }

        async let clientRow = client(id: appointment.clientID)
        async let planRow = workoutPlan(id: planID)
        let (resolvedClient, resolvedPlan) = try await (clientRow, planRow)
        let tree = try await workoutTree(plan: resolvedPlan)

        let titleSession = appointment.title
            .replacingOccurrences(of: "Allenamento —", with: "")
            .replacingOccurrences(of: "Allenamento -", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let titleDayID = tree.days.first {
            $0.day.name.compare(titleSession, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }?.id

        var slotDayID: UUID?
        if let slotID = appointment.workoutScheduleSlotID {
            let slot: WorkoutScheduleSlotReference? = try? await client
                .from("workout_schedule_slots")
                .select("workout_day_id")
                .eq("id", value: slotID.uuidString)
                .single()
                .execute()
                .value
            slotDayID = slot?.workoutDayID
        }

        return AppointmentWorkoutContext(
            client: resolvedClient,
            tree: tree,
            workoutDayID: titleDayID ?? slotDayID
        )
    }

    func updateWorkoutExerciseLoad(exerciseID: UUID, loadKg: Double) async throws -> WorkoutLoadUpdateResult {
        let payload = WorkoutLoadUpdatePayload(exerciseID: exerciseID, loadKg: loadKg)
        return try await client
            .rpc("set_client_workout_exercise_load", params: payload)
            .execute()
            .value
    }

    func exerciseLibrary(limit: Int = 500) async throws -> [ExerciseLibraryItem] {
        try await client
            .from("exercises")
            .select("id,name,muscle_group,instructions,description,is_system,video_url,work_line:work_lines(name)")
            .order("name", ascending: true)
            .limit(limit)
            .execute()
            .value
    }

    func exerciseVideo(exerciseID: UUID) async throws -> ExerciseVideoRecord? {
        var rows: [ExerciseVideoRecord] = try await client
            .from("exercise_videos")
            .select()
            .eq("exercise_id", value: exerciseID.uuidString)
            .limit(1)
            .execute()
            .value
        guard !rows.isEmpty else { return nil }
        if let path = rows[0].storagePath {
            rows[0].signedURL = try await client.storage
                .from("exercise-videos")
                .createSignedURL(path: path, expiresIn: 3_600)
        }
        return rows[0]
    }

    func saveExerciseVideoFile(
        exerciseID: UUID,
        trainerID: UUID,
        data: Data,
        originalFilename: String,
        mimeType: String
    ) async throws -> ExerciseVideoRecord {
        guard data.count <= Self.maximumExerciseVideoBytes else {
            throw AppError.storage("Il video supera il limite di 50 MB.")
        }
        guard Self.allowedVideoMIMETypes.contains(mimeType), Self.hasISOBMFFSignature(data) else {
            throw AppError.validation("Il file selezionato non è un video MP4 o MOV valido.")
        }
        let fileExtension = mimeType == "video/quicktime" ? "mov" : "mp4"
        let path = "\(trainerID.uuidString.lowercased())/exercises/\(exerciseID.uuidString.lowercased())/\(UUID().uuidString.lowercased()).\(fileExtension)"
        let oldVideo = try await exerciseVideo(exerciseID: exerciseID)

        try await client.storage.from("exercise-videos").upload(
            path,
            data: data,
            options: FileOptions(cacheControl: "3600", contentType: mimeType, upsert: false)
        )
        do {
            let payload = ExerciseVideoPayload(
                trainerID: trainerID,
                exerciseID: exerciseID,
                sourceType: "storage",
                storagePath: path,
                externalURL: nil,
                originalFilename: String(originalFilename.prefix(255)),
                mimeType: mimeType,
                fileSizeBytes: data.count
            )
            try await persistExerciseVideo(payload, existing: oldVideo)
            if let oldPath = oldVideo?.storagePath, oldPath != path {
                _ = try? await client.storage.from("exercise-videos").remove(paths: [oldPath])
            }
            guard let saved = try await exerciseVideo(exerciseID: exerciseID) else {
                throw AppError.backend("Il video è stato caricato ma il record non è disponibile.")
            }
            return saved
        } catch {
            _ = try? await client.storage.from("exercise-videos").remove(paths: [path])
            throw error
        }
    }

    func saveExerciseVideoLink(exerciseID: UUID, trainerID: UUID, rawURL: String) async throws -> ExerciseVideoRecord {
        guard let url = Self.safeHTTPSURL(rawURL) else {
            throw AppError.validation("Inserisci un URL HTTPS valido.")
        }
        let oldVideo = try await exerciseVideo(exerciseID: exerciseID)
        let payload = ExerciseVideoPayload(
            trainerID: trainerID,
            exerciseID: exerciseID,
            sourceType: "external",
            storagePath: nil,
            externalURL: url.absoluteString,
            originalFilename: nil,
            mimeType: nil,
            fileSizeBytes: nil
        )
        try await persistExerciseVideo(payload, existing: oldVideo)
        if let oldPath = oldVideo?.storagePath {
            _ = try? await client.storage.from("exercise-videos").remove(paths: [oldPath])
        }
        guard let saved = try await exerciseVideo(exerciseID: exerciseID) else {
            throw AppError.backend("Il link è stato salvato ma il record non è disponibile.")
        }
        return saved
    }

    func deleteExerciseVideo(_ video: ExerciseVideoRecord) async throws {
        try await client.from("exercise_videos").delete().eq("id", value: video.id.uuidString).execute()
        if let path = video.storagePath {
            _ = try? await client.storage.from("exercise-videos").remove(paths: [path])
        }
    }

    private func persistExerciseVideo(_ payload: ExerciseVideoPayload, existing: ExerciseVideoRecord?) async throws {
        if let existing {
            try await client.from("exercise_videos").update(payload).eq("id", value: existing.id.uuidString).execute()
        } else {
            try await client.from("exercise_videos").insert(payload).execute()
        }
    }

    private static let allowedVideoMIMETypes: Set<String> = ["video/mp4", "video/quicktime"]

    private static func hasISOBMFFSignature(_ data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        return String(data: data.subdata(in: 4..<8), encoding: .ascii) == "ftyp"
    }

    static func safeHTTPSURL(_ rawValue: String?) -> URL? {
        guard let rawValue,
              let components = URLComponents(string: rawValue.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              let url = components.url else { return nil }
        return url
    }

    func nutritionPlans(clientID: UUID) async throws -> [NutritionPlan] {
        try await client.rpc("sync_expired_nutrition_plans").execute()
        return try await client
            .from("nutrition_plans")
            .select()
            .eq("client_id", value: clientID.uuidString)
            .order("created_at", ascending: false)
            .limit(60)
            .execute()
            .value
    }

    func nutritionTree(plan: NutritionPlan) async throws -> NutritionTree {
        let strategies: [NutritionStrategy] = try await client
            .from("nutrition_plan_strategies")
            .select()
            .eq("nutrition_plan_id", value: plan.id.uuidString)
            .limit(1)
            .execute()
            .value
        let days: [NutritionDay] = try await client
            .from("nutrition_plan_days")
            .select()
            .eq("nutrition_plan_id", value: plan.id.uuidString)
            .order("position", ascending: true)
            .execute()
            .value
        guard !days.isEmpty else { return NutritionTree(plan: plan, strategy: strategies.first, days: []) }
        let meals: [NutritionMeal] = try await client
            .from("nutrition_meals")
            .select()
            .in("nutrition_plan_day_id", values: days.map { $0.id.uuidString })
            .order("position", ascending: true)
            .execute()
            .value
        guard !meals.isEmpty else {
            return NutritionTree(plan: plan, strategy: strategies.first, days: days.map { NutritionDayDetail(day: $0, meals: []) })
        }
        let items: [NutritionMealItem] = try await client
            .from("nutrition_meal_items")
            .select()
            .in("meal_id", values: meals.map { $0.id.uuidString })
            .order("position", ascending: true)
            .execute()
            .value
        let details = days.map { day in
            NutritionDayDetail(
                day: day,
                meals: meals.filter { $0.nutritionPlanDayID == day.id }.map { meal in
                    NutritionMealDetail(meal: meal, items: items.filter { $0.mealID == meal.id })
                }
            )
        }
        return NutritionTree(plan: plan, strategy: strategies.first, days: details)
    }

    func photos(clientID: UUID) async throws -> [ClientPhoto] {
        var rows: [ClientPhoto] = try await client
            .from("client_photos")
            .select()
            .eq("client_id", value: clientID.uuidString)
            .order("taken_on", ascending: false)
            .limit(100)
            .execute()
            .value
        for index in rows.indices {
            rows[index].signedURL = try? await client.storage
                .from("client-documents")
                .createSignedURL(path: rows[index].storagePath, expiresIn: 900)
        }
        return rows
    }

    func uploadPhoto(
        data: Data,
        clientID: UUID,
        trainerID: UUID,
        title: String,
        date: Date,
        viewType: PhotoViewType,
        notes: String?
    ) async throws -> ClientPhoto {
        guard data.count <= 10_000_000 else { throw AppError.storage("La foto supera il limite di 10 MB.") }
        let photoID = UUID()
        let fileName = "progress-\(GMDate.dateKey(date)).jpg"
        let path = "\(trainerID.uuidString.lowercased())/\(clientID.uuidString.lowercased())/photos/\(photoID.uuidString.lowercased())-\(fileName)"
        try await client.storage.from("client-documents").upload(
            path,
            data: data,
            options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: false)
        )
        do {
            let payload = ClientPhotoPayload(
                id: photoID,
                trainerID: trainerID,
                clientID: clientID,
                title: title,
                takenOn: GMDate.dateKey(date),
                viewType: viewType,
                fileName: fileName,
                storagePath: path,
                mimeType: "image/jpeg",
                sizeBytes: data.count,
                notes: notes
            )
            var row: ClientPhoto = try await client
                .from("client_photos")
                .insert(payload)
                .select()
                .single()
                .execute()
                .value
            row.signedURL = try? await client.storage.from("client-documents").createSignedURL(path: path, expiresIn: 900)
            return row
        } catch {
            _ = try? await client.storage.from("client-documents").remove(paths: [path])
            throw error
        }
    }

    func payments(clientID: UUID? = nil, limit: Int = 150) async throws -> [Payment] {
        if let clientID {
            return try await client
                .from("payments")
                .select("*, client:clients(first_name,last_name)")
                .eq("client_id", value: clientID.uuidString)
                .order("due_date", ascending: false)
                .limit(limit)
                .execute()
                .value
        }
        return try await client
            .from("payments")
            .select("*, client:clients(first_name,last_name)")
            .order("due_date", ascending: false)
            .limit(limit)
            .execute()
            .value
    }

    func subscriptions(clientID: UUID? = nil, limit: Int = 150) async throws -> [ClientSubscription] {
        if let clientID {
            return try await client
                .from("client_subscriptions")
                .select("*, client:clients(first_name,last_name)")
                .eq("client_id", value: clientID.uuidString)
                .order("expires_on", ascending: true)
                .limit(limit)
                .execute()
                .value
        }
        return try await client
            .from("client_subscriptions")
            .select("*, client:clients(first_name,last_name)")
            .order("expires_on", ascending: true)
            .limit(limit)
            .execute()
            .value
    }

    func renewSubscription(id: UUID, paidOn: Date, amountCents: Int, notes: String?) async throws {
        let payload = PaymentRenewalPayload(
            subscriptionID: id,
            paidOn: GMDate.dateKey(paidOn),
            amountCents: amountCents,
            notes: notes
        )
        try await client.rpc("renew_client_subscription", params: payload).execute()
    }

    func progressEntries(clientID: UUID, limit: Int = 30) async throws -> [ProgressEntry] {
        try await client
            .from("progress_entries")
            .select()
            .eq("client_id", value: clientID.uuidString)
            .order("recorded_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }

    func adminDashboard() async throws -> AdminDashboardData {
        try await client.functions.invoke("admin-dashboard")
    }

    func createTrainer(_ request: AdminCreateTrainerRequest) async throws -> AdminCreatedTrainer {
        do {
            let response: AdminCreateTrainerResponse = try await client.functions.invoke(
                "admin-create-trainer",
                options: FunctionInvokeOptions(body: request)
            )
            return response.trainer
        } catch FunctionsError.httpError(_, let data) {
            if let payload = try? JSONDecoder().decode(EdgeFunctionErrorPayload.self, from: data) {
                throw AppError.backend(payload.error)
            }
            throw AppError.backend("Creazione del Trainer non riuscita.")
        }
    }

    private static func agendaSort(lhs: AgendaTask, rhs: AgendaTask) -> Bool {
        let rank: [AgendaPriority: Int] = [.high: 0, .normal: 1, .low: 2]
        let left = rank[lhs.normalizedPriority] ?? 1
        let right = rank[rhs.normalizedPriority] ?? 1
        if left != right { return left < right }
        let leftDate = "\(lhs.taskDate ?? "9999-12-31") \(lhs.taskTime ?? "23:59")"
        let rightDate = "\(rhs.taskDate ?? "9999-12-31") \(rhs.taskTime ?? "23:59")"
        return leftDate == rightDate ? lhs.createdAt < rhs.createdAt : leftDate < rightDate
    }
}

private struct WorkoutScheduleSlotReference: Decodable, Sendable {
    let workoutDayID: UUID
    enum CodingKeys: String, CodingKey { case workoutDayID = "workout_day_id" }
}

private struct HeartbeatResponse: Decodable, Sendable {
    let success: Bool
    let serverTime: String
}

private struct EdgeFunctionErrorPayload: Decodable, Sendable {
    let error: String
}
