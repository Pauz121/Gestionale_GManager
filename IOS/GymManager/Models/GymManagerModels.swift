import Foundation

enum AppRole: String, Codable, Hashable, Sendable {
    case trainer
    case superAdmin = "super_admin"
    case client
}

enum AccountStatus: String, Codable, Hashable, Sendable {
    case pending, active, inactive, suspended
}

struct GMUser: Identifiable, Equatable, Sendable {
    let id: UUID
    let username: String
    let displayName: String
    let role: AppRole
    let status: AccountStatus
    let isActive: Bool
    let isDemo: Bool
}

struct ProfileRow: Codable, Sendable {
    let id: UUID
    let username: String
    let displayName: String
    let role: AppRole
    let status: AccountStatus
    let isActive: Bool?
    let isDemo: Bool

    enum CodingKeys: String, CodingKey {
        case id, username, role, status
        case displayName = "display_name"
        case isActive = "is_active"
        case isDemo = "is_demo"
    }

    var user: GMUser {
        GMUser(
            id: id,
            username: username,
            displayName: displayName,
            role: role,
            status: status,
            isActive: isActive == true && status == .active,
            isDemo: isDemo
        )
    }
}

struct TrainerRow: Codable, Identifiable, Sendable {
    let id: UUID
    let profileID: UUID
    let firstName: String
    let lastName: String
    let businessName: String?
    let contactEmail: String?
    let phone: String?
    let maxClients: Int
    let timezone: String

    enum CodingKeys: String, CodingKey {
        case id, phone, timezone
        case profileID = "profile_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case businessName = "business_name"
        case contactEmail = "contact_email"
        case maxClients = "max_clients"
    }
}

enum ClientStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case active, paused, archived

    var label: String {
        switch self { case .active: "Attivo"; case .paused: "In pausa"; case .archived: "Archiviato" }
    }
}

struct Client: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let trainerID: UUID
    let firstName: String
    let lastName: String
    let email: String?
    let phone: String?
    let birthDate: String?
    let status: ClientStatus
    let goals: String?
    let initialWeightKg: Double?
    let startedOn: String

    enum CodingKeys: String, CodingKey {
        case id, email, phone, status, goals
        case trainerID = "trainer_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case birthDate = "birth_date"
        case initialWeightKg = "initial_weight_kg"
        case startedOn = "started_on"
    }

    var fullName: String { "\(firstName) \(lastName)" }
    var initials: String { "\(firstName.first.map(String.init) ?? "")\(lastName.first.map(String.init) ?? "")" }
}

struct ClientName: Codable, Sendable {
    let firstName: String
    let lastName: String
    enum CodingKeys: String, CodingKey { case firstName = "first_name"; case lastName = "last_name" }
    var fullName: String { "\(firstName) \(lastName)" }
}

enum AppointmentType: String, Codable, CaseIterable, Hashable, Sendable {
    case training
    case nutritionCheck = "nutrition_check"
    case assessment
    case other
    var label: String {
        switch self { case .training: "Allenamento"; case .nutritionCheck: "Controllo nutrizione"; case .assessment: "Valutazione"; case .other: "Altro" }
    }
}

enum AppointmentStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case scheduled, completed, cancelled
    case noShow = "no_show"
    var label: String {
        switch self { case .scheduled: "Programmato"; case .completed: "Completato"; case .cancelled: "Annullato"; case .noShow: "Assente" }
    }
}

struct Appointment: Codable, Identifiable, Sendable {
    let id: UUID
    let trainerID: UUID
    let clientID: UUID
    let title: String
    let appointmentType: AppointmentType
    let startsAt: String
    let endsAt: String
    let status: AppointmentStatus
    let location: String?
    let notes: String?
    let clientVisible: Bool
    let workoutPlanID: UUID?
    let workoutScheduleSlotID: UUID?
    let occurrenceDate: String?
    let client: ClientName?

    enum CodingKeys: String, CodingKey {
        case id, title, status, location, notes, client
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case appointmentType = "appointment_type"
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case clientVisible = "client_visible"
        case workoutPlanID = "workout_plan_id"
        case workoutScheduleSlotID = "workout_schedule_slot_id"
        case occurrenceDate = "occurrence_date"
    }

    var clientName: String { client?.fullName ?? "Cliente" }
    var isGeneratedByPlan: Bool { workoutPlanID != nil }
    var startDate: Date? { GMDate.fromISO(startsAt) }
    var endDate: Date? { GMDate.fromISO(endsAt) }
}

struct AppointmentPayload: Encodable, Sendable {
    let trainerID: UUID?
    let clientID: UUID
    let title: String
    let appointmentType: AppointmentType
    let startsAt: String
    let endsAt: String
    let status: AppointmentStatus
    let location: String?
    let notes: String?
    let clientVisible: Bool

    enum CodingKeys: String, CodingKey {
        case title, status, location, notes
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case appointmentType = "appointment_type"
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case clientVisible = "client_visible"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(trainerID, forKey: .trainerID)
        try container.encode(clientID, forKey: .clientID)
        try container.encode(title, forKey: .title)
        try container.encode(appointmentType, forKey: .appointmentType)
        try container.encode(startsAt, forKey: .startsAt)
        try container.encode(endsAt, forKey: .endsAt)
        try container.encode(status, forKey: .status)
        try container.encode(location, forKey: .location)
        try container.encode(notes, forKey: .notes)
        try container.encode(clientVisible, forKey: .clientVisible)
    }
}

enum AgendaPriority: String, Codable, CaseIterable, Hashable, Sendable {
    case low, normal, high
    var label: String { switch self { case .low: "Bassa"; case .normal: "Media"; case .high: "Alta" } }
}

struct AgendaTask: Codable, Identifiable, Sendable {
    let id: UUID
    let trainerID: UUID
    let clientID: UUID?
    let title: String?
    let content: String
    let taskDate: String?
    let taskTime: String?
    let priority: String
    let completedAt: String?
    let systemTag: String?
    let client: ClientName?
    let createdAt: String
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, content, priority, client
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case taskDate = "task_date"
        case taskTime = "task_time"
        case completedAt = "completed_at"
        case systemTag = "system_tag"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var displayTitle: String {
        guard let title, !title.isEmpty else { return content }
        return title
    }
    var normalizedPriority: AgendaPriority { priority == "urgent" ? .high : AgendaPriority(rawValue: priority) ?? .normal }
    var isCompleted: Bool { completedAt != nil }
}

struct AgendaTaskPayload: Encodable, Sendable {
    let trainerID: UUID?
    let clientID: UUID?
    let category = "agenda_task"
    let title: String
    let content: String
    let taskDate: String?
    let taskTime: String?
    let priority: AgendaPriority
    let visibility = "trainer_only"

    enum CodingKeys: String, CodingKey {
        case category, title, content, priority, visibility
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case taskDate = "task_date"
        case taskTime = "task_time"
    }


    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(trainerID, forKey: .trainerID)
        try container.encode(clientID, forKey: .clientID)
        try container.encode(category, forKey: .category)
        try container.encode(title, forKey: .title)
        try container.encode(content, forKey: .content)
        try container.encode(taskDate, forKey: .taskDate)
        try container.encode(taskTime, forKey: .taskTime)
        try container.encode(priority, forKey: .priority)
        try container.encode(visibility, forKey: .visibility)
    }
}

struct AgendaCompletionPayload: Encodable, Sendable {
    let completedAt: String?
    enum CodingKeys: String, CodingKey { case completedAt = "completed_at" }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(completedAt, forKey: .completedAt)
    }
}

struct PaymentRenewalPayload: Encodable, Sendable {
    let subscriptionID: UUID
    let paidOn: String
    let amountCents: Int
    let notes: String?
    enum CodingKeys: String, CodingKey {
        case subscriptionID = "p_subscription_id"
        case paidOn = "p_paid_on"
        case amountCents = "p_amount_cents"
        case notes = "p_notes"
    }
}

struct HeartbeatPayload: Encodable, Sendable {
    let event: String
}

struct Payment: Codable, Identifiable, Sendable {
    let id: UUID
    let trainerID: UUID
    let clientID: UUID
    let amountCents: Int
    let currency: String
    let dueDate: String
    let paidAt: String?
    let status: String
    let method: String?
    let notes: String?
    let subscriptionID: UUID?
    let client: ClientName?

    enum CodingKeys: String, CodingKey {
        case id, currency, status, method, notes, client
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case amountCents = "amount_cents"
        case dueDate = "due_date"
        case paidAt = "paid_at"
        case subscriptionID = "subscription_id"
    }
}

struct ClientSubscription: Codable, Identifiable, Sendable {
    let id: UUID
    let trainerID: UUID
    let clientID: UUID
    let planType: String
    let paymentMethod: String
    let amountCents: Int
    let currency: String
    let startsOn: String
    let expiresOn: String
    let status: String
    let lastPaymentDate: String?
    let nextPaymentDate: String?
    let notes: String?
    let client: ClientName?

    enum CodingKeys: String, CodingKey {
        case id, currency, status, notes, client
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case planType = "plan_type"
        case paymentMethod = "payment_method"
        case amountCents = "amount_cents"
        case startsOn = "starts_on"
        case expiresOn = "expires_on"
        case lastPaymentDate = "last_payment_date"
        case nextPaymentDate = "next_payment_date"
    }
}

struct ProgressEntry: Codable, Identifiable, Sendable {
    let id: UUID
    let clientID: UUID
    let recordedAt: String
    let weightKg: Double?
    let measurements: ProgressMeasurements?
    let notes: String?
    enum CodingKeys: String, CodingKey {
        case id, measurements, notes
        case clientID = "client_id"
        case recordedAt = "recorded_at"
        case weightKg = "weight_kg"
    }
}

struct ProgressMeasurements: Codable, Sendable {
    let bodyFatPercent: Double?

    enum CodingKeys: String, CodingKey {
        case bodyFatPercent = "body_fat_percent"
    }
}

struct WorkoutPlan: Codable, Identifiable, Sendable {
    let id: UUID
    let clientID: UUID?
    let title: String
    let description: String?
    let status: String
    let startsOn: String?
    let endsOn: String?
    let planKind: String
    let durationWeeks: Int?
    let currentWeek: Int
    let trainingMode: String?
    let publishedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, description, status
        case clientID = "client_id"
        case startsOn = "starts_on"
        case endsOn = "ends_on"
        case planKind = "plan_kind"
        case durationWeeks = "duration_weeks"
        case currentWeek = "current_week"
        case trainingMode = "training_mode"
        case publishedAt = "published_at"
    }

    var effectiveWeek: Int {
        guard status == "active", let startsOn, let start = GMDate.fromDateKey(startsOn) else { return max(1, currentWeek) }
        let days = GMDate.calendar.dateComponents([.day], from: start, to: Date()).day ?? 0
        return min(durationWeeks ?? 104, max(1, days / 7 + 1))
    }
}

struct WorkoutDay: Codable, Identifiable, Sendable {
    let id: UUID
    let workoutPlanID: UUID
    let name: String
    let weekday: Int?
    let notes: String?
    let dayOrder: Int
    enum CodingKeys: String, CodingKey {
        case id, name, weekday, notes
        case workoutPlanID = "workout_plan_id"
        case dayOrder = "day_order"
    }
}

struct ExerciseSummary: Codable, Sendable {
    let id: UUID?
    let name: String
    let videoURL: String?
    let description: String?
    let defaultTempo: String?
    enum CodingKeys: String, CodingKey {
        case id, name, description
        case videoURL = "video_url"
        case defaultTempo = "default_tempo"
    }
}

struct ExerciseWorkLineSummary: Codable, Sendable {
    let name: String
}

struct ExerciseLibraryItem: Codable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let muscleGroup: String?
    let instructions: String?
    let description: String?
    let isSystem: Bool
    let videoURL: String?
    let workLine: ExerciseWorkLineSummary?

    enum CodingKeys: String, CodingKey {
        case id, name, instructions, description
        case muscleGroup = "muscle_group"
        case isSystem = "is_system"
        case videoURL = "video_url"
        case workLine = "work_line"
    }
}

struct ExerciseVideoRecord: Codable, Identifiable, Sendable {
    let id: UUID
    let trainerID: UUID
    let exerciseID: UUID
    let sourceType: String
    let storagePath: String?
    let externalURL: String?
    let originalFilename: String?
    let mimeType: String?
    let fileSizeBytes: Int?
    var signedURL: URL? = nil

    enum CodingKeys: String, CodingKey {
        case id
        case trainerID = "trainer_id"
        case exerciseID = "exercise_id"
        case sourceType = "source_type"
        case storagePath = "storage_path"
        case externalURL = "external_url"
        case originalFilename = "original_filename"
        case mimeType = "mime_type"
        case fileSizeBytes = "file_size_bytes"
    }
}

struct ExerciseVideoPayload: Encodable, Sendable {
    let trainerID: UUID
    let exerciseID: UUID
    let sourceType: String
    let storagePath: String?
    let externalURL: String?
    let originalFilename: String?
    let mimeType: String?
    let fileSizeBytes: Int?

    enum CodingKeys: String, CodingKey {
        case trainerID = "trainer_id"
        case exerciseID = "exercise_id"
        case sourceType = "source_type"
        case storagePath = "storage_path"
        case externalURL = "external_url"
        case originalFilename = "original_filename"
        case mimeType = "mime_type"
        case fileSizeBytes = "file_size_bytes"
    }
}

struct ProgressionWeek: Codable, Identifiable, Sendable {
    let id: UUID
    let weekNumber: Int
    let setsText: String?
    let repetitionsText: String?
    let notes: String?
    enum CodingKeys: String, CodingKey {
        case id, notes
        case weekNumber = "week_number"
        case setsText = "sets_text"
        case repetitionsText = "repetitions_text"
    }
}

struct ProgressionSummary: Codable, Sendable {
    let name: String
    let cadence: String?
    let weeks: [ProgressionWeek]?
    enum CodingKeys: String, CodingKey { case name, cadence; case weeks = "workout_progression_weeks" }
}

struct WorkoutLoadOverride: Codable, Identifiable, Sendable {
    let id: UUID
    let loadKg: Double
    let effectiveFromWeek: Int
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case loadKg = "load_kg"
        case effectiveFromWeek = "effective_from_week"
        case createdAt = "created_at"
    }
}

struct WorkoutExercise: Codable, Identifiable, Sendable {
    let id: UUID
    let workoutDayID: UUID
    let sets: Int?
    let repetitions: String?
    let restSeconds: Int?
    let loadKg: Double?
    let rir: Double?
    let notes: String?
    let exerciseOrder: Int
    let methodMode: String
    let tempoOverride: String?
    let exercise: ExerciseSummary?
    let progression: ProgressionSummary?
    let loadOverrides: [WorkoutLoadOverride]?

    enum CodingKeys: String, CodingKey {
        case id, sets, repetitions, notes, exercise, progression
        case workoutDayID = "workout_day_id"
        case restSeconds = "rest_seconds"
        case loadKg = "load_kg"
        case rir
        case exerciseOrder = "exercise_order"
        case methodMode = "method_mode"
        case tempoOverride = "tempo_override"
        case loadOverrides = "load_overrides"
    }


    func resolvedLoad(forWeek week: Int) -> Double? {
        let applicable = loadOverrides?
            .filter { $0.effectiveFromWeek <= week }
            .max { $0.effectiveFromWeek < $1.effectiveFromWeek }
        return applicable?.loadKg ?? loadKg
    }
}

struct WorkoutLoadUpdatePayload: Encodable, Sendable {
    let exerciseID: UUID
    let loadKg: Double

    enum CodingKeys: String, CodingKey {
        case exerciseID = "p_exercise_id"
        case loadKg = "p_load_kg"
    }
}

struct WorkoutLoadUpdateResult: Decodable, Sendable {
    let exerciseID: UUID
    let loadKg: Double
    let effectiveFromWeek: Int

    enum CodingKeys: String, CodingKey {
        case exerciseID = "exerciseId"
        case loadKg, effectiveFromWeek
    }
}

struct WorkoutDayDetail: Identifiable, Sendable {
    let day: WorkoutDay
    let exercises: [WorkoutExercise]
    var id: UUID { day.id }
}

struct WorkoutTree: Sendable {
    let plan: WorkoutPlan
    let days: [WorkoutDayDetail]
}

struct AppointmentWorkoutContext: Sendable {
    let client: Client
    let tree: WorkoutTree
    let workoutDayID: UUID?
}

struct NutritionPlan: Codable, Identifiable, Sendable {
    let id: UUID
    let clientID: UUID?
    let name: String
    let status: String
    let startsOn: String?
    let endsOn: String?
    let planKind: String
    let versionNumber: Int
    let targetKcal: Double?
    let targetProteinG: Double?
    let targetCarbohydratesG: Double?
    let targetFatG: Double?
    let calculatedTargetKcal: Double?
    let scheduleMode: String
    let durationWeeks: Int?
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case id, name, status, notes
        case clientID = "client_id"
        case startsOn = "starts_on"
        case endsOn = "ends_on"
        case planKind = "plan_kind"
        case versionNumber = "version_number"
        case targetKcal = "target_kcal"
        case targetProteinG = "target_protein_g"
        case targetCarbohydratesG = "target_carbohydrates_g"
        case targetFatG = "target_fat_g"
        case calculatedTargetKcal = "calculated_target_kcal"
        case scheduleMode = "schedule_mode"
        case durationWeeks = "duration_weeks"
    }
}

struct NutritionDay: Codable, Identifiable, Sendable {
    let id: UUID
    let nutritionPlanID: UUID
    let dayNumber: Int
    let name: String
    let notes: String?
    let position: Int
    let weekday: Int?
    let dayType: String
    let targetProteinG: Double?
    let targetCarbohydratesG: Double?
    let targetFatG: Double?
    let calculatedTargetKcal: Double?

    enum CodingKeys: String, CodingKey {
        case id, name, notes, position, weekday
        case nutritionPlanID = "nutrition_plan_id"
        case dayNumber = "day_number"
        case dayType = "day_type"
        case targetProteinG = "target_protein_g"
        case targetCarbohydratesG = "target_carbohydrates_g"
        case targetFatG = "target_fat_g"
        case calculatedTargetKcal = "calculated_target_kcal"
    }
}

struct NutritionMeal: Codable, Identifiable, Sendable {
    let id: UUID
    let nutritionPlanDayID: UUID
    let name: String
    let notes: String?
    let position: Int
    enum CodingKeys: String, CodingKey {
        case id, name, notes, position
        case nutritionPlanDayID = "nutrition_plan_day_id"
    }
}

struct NutritionMealItem: Codable, Identifiable, Sendable {
    let id: UUID
    let mealID: UUID
    let foodName: String
    let brand: String?
    let quantity: Double?
    let unit: String
    let referenceAmount: Double
    let caloriesKcal: Double?
    let proteinG: Double?
    let carbohydratesG: Double?
    let fatG: Double?
    let position: Int
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case id, brand, quantity, unit, position, notes
        case mealID = "meal_id"
        case foodName = "food_name"
        case referenceAmount = "reference_amount"
        case caloriesKcal = "calories_kcal"
        case proteinG = "protein_g"
        case carbohydratesG = "carbohydrates_g"
        case fatG = "fat_g"
    }
}

struct NutritionMealDetail: Identifiable, Sendable {
    let meal: NutritionMeal
    let items: [NutritionMealItem]
    var id: UUID { meal.id }
}

struct NutritionDayDetail: Identifiable, Sendable {
    let day: NutritionDay
    let meals: [NutritionMealDetail]
    var id: UUID { day.id }
}

struct NutritionTree: Sendable {
    let plan: NutritionPlan
    let strategy: NutritionStrategy?
    let days: [NutritionDayDetail]
}

struct NutritionStrategy: Codable, Identifiable, Sendable {
    let id: UUID
    let nutritionPlanID: UUID
    let strategyMode: String
    let baseProteinG: Double
    let baseCarbohydratesG: Double
    let baseFatG: Double
    let onProteinG: Double?
    let onCarbohydratesG: Double?
    let onFatG: Double?
    let offProteinG: Double?
    let offCarbohydratesG: Double?
    let offFatG: Double?
    let carbohydrateStepG: Double
    let fatStepG: Double
    let intervalDays: Int
    let durationDays: Int
    let carbohydrateLimitG: Double?
    let fatLimitG: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case nutritionPlanID = "nutrition_plan_id"
        case strategyMode = "strategy_mode"
        case baseProteinG = "base_protein_g"
        case baseCarbohydratesG = "base_carbohydrates_g"
        case baseFatG = "base_fat_g"
        case onProteinG = "on_protein_g"
        case onCarbohydratesG = "on_carbohydrates_g"
        case onFatG = "on_fat_g"
        case offProteinG = "off_protein_g"
        case offCarbohydratesG = "off_carbohydrates_g"
        case offFatG = "off_fat_g"
        case carbohydrateStepG = "carbohydrate_step_g"
        case fatStepG = "fat_step_g"
        case intervalDays = "interval_days"
        case durationDays = "duration_days"
        case carbohydrateLimitG = "carbohydrate_limit_g"
        case fatLimitG = "fat_limit_g"
    }
}

enum PhotoViewType: String, Codable, CaseIterable, Hashable, Sendable {
    case front, side, back, other
    var label: String { switch self { case .front: "Frontale"; case .side: "Laterale"; case .back: "Posteriore"; case .other: "Altro" } }
}

struct ClientPhoto: Codable, Identifiable, Sendable {
    let id: UUID
    let trainerID: UUID
    let clientID: UUID
    let title: String
    let takenOn: String
    let viewType: PhotoViewType
    let fileName: String
    let storagePath: String
    let mimeType: String
    let sizeBytes: Int
    let notes: String?
    var signedURL: URL?

    enum CodingKeys: String, CodingKey {
        case id, title, notes
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case takenOn = "taken_on"
        case viewType = "view_type"
        case fileName = "file_name"
        case storagePath = "storage_path"
        case mimeType = "mime_type"
        case sizeBytes = "size_bytes"
    }
}

struct ClientPhotoPayload: Encodable, Sendable {
    let id: UUID
    let trainerID: UUID
    let clientID: UUID
    let title: String
    let takenOn: String
    let viewType: PhotoViewType
    let fileName: String
    let storagePath: String
    let mimeType: String
    let sizeBytes: Int
    let notes: String?
    enum CodingKeys: String, CodingKey {
        case id, title, notes
        case trainerID = "trainer_id"
        case clientID = "client_id"
        case takenOn = "taken_on"
        case viewType = "view_type"
        case fileName = "file_name"
        case storagePath = "storage_path"
        case mimeType = "mime_type"
        case sizeBytes = "size_bytes"
    }
}

struct AdminTrainerSummary: Codable, Identifiable, Sendable {
    let userID: UUID
    let trainerID: UUID?
    let username: String
    let displayName: String
    let firstName: String
    let lastName: String
    let businessName: String?
    let contactEmail: String?
    let phone: String?
    let status: AccountStatus
    let isDemo: Bool
    let lastLoginAt: String?
    let lastSeenAt: String?
    let clientCount: Int
    let activeClientCount: Int
    let maxClients: Int
    let appointmentsToday: Int
    let activeWorkoutPlans: Int
    let activeNutritionPlans: Int
    let createdAt: String

    var id: UUID { userID }
    enum CodingKeys: String, CodingKey {
        case username, displayName, firstName, lastName, businessName, contactEmail, phone, status, isDemo,
             lastLoginAt, lastSeenAt, clientCount, activeClientCount, maxClients, appointmentsToday,
             activeWorkoutPlans, activeNutritionPlans, createdAt
        case userID = "userId"
        case trainerID = "trainerId"
    }
}

struct AdminDashboardStats: Codable, Sendable {
    let totalTrainers: Int
    let activeTrainers: Int
    let onlineTrainers: Int
    let demoTrainers: Int
    let totalClients: Int
    let activeClients: Int
    let appointmentsToday: Int
    let activeWorkoutPlans: Int
    let activeNutritionPlans: Int
}

struct AdminActivity: Codable, Identifiable, Sendable {
    let id: UUID
    let action: String
    let createdAt: String
    enum CodingKeys: String, CodingKey { case id, action; case createdAt = "created_at" }
}

struct AdminDashboardData: Codable, Sendable {
    let stats: AdminDashboardStats
    let trainers: [AdminTrainerSummary]
    let activity: [AdminActivity]
    let onlineWindowSeconds: Int
    let generatedAt: String
}

struct AdminCreateTrainerRequest: Encodable, Sendable {
    let username: String
    let password: String
    let firstName: String
    let lastName: String
    let businessName: String?
    let contactEmail: String?
    let phone: String?
    let maxClients: Int
}

struct AdminCreatedTrainer: Decodable, Sendable {
    let id: UUID
    let username: String
    let status: AccountStatus
    let isDemo: Bool
    let maxClients: Int
}

struct AdminCreateTrainerResponse: Decodable, Sendable {
    let trainer: AdminCreatedTrainer
}

struct TrainerHomeSnapshot: Sendable {
    let activeClients: Int
    let clients: [Client]
    let appointmentsToday: [Appointment]
    let openTasks: [AgendaTask]
    let subscriptions: [ClientSubscription]
}
