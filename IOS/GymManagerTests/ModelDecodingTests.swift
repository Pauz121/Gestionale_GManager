import XCTest
@testable import GymManager

final class ModelDecodingTests: XCTestCase {
    func testAdminDashboardUsesEdgeFunctionShape() throws {
        let json = #"{"stats":{"totalTrainers":1,"activeTrainers":1,"onlineTrainers":1,"demoTrainers":1,"totalClients":2,"activeClients":1,"appointmentsToday":3,"activeWorkoutPlans":1,"activeNutritionPlans":1},"trainers":[],"activity":[],"onlineWindowSeconds":120,"generatedAt":"2026-08-24T10:00:00Z"}"#
        let decoded = try JSONDecoder().decode(AdminDashboardData.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.stats.activeClients, 1)
        XCTAssertEqual(decoded.onlineWindowSeconds, 120)
    }

    func testAdminCreateTrainerUsesEdgeFunctionShape() throws {
        let json = #"{"trainer":{"id":"B59136B7-5CB4-4376-A74B-0C081F32C38A","username":"trainer.rossi","status":"active","isDemo":false,"maxClients":35}}"#
        let decoded = try JSONDecoder().decode(AdminCreateTrainerResponse.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.trainer.username, "trainer.rossi")
        XCTAssertEqual(decoded.trainer.status, .active)
        XCTAssertEqual(decoded.trainer.maxClients, 35)
        XCTAssertFalse(decoded.trainer.isDemo)
    }

    func testAdminCreateTrainerRequestOnlyContainsAllowedFields() throws {
        let request = AdminCreateTrainerRequest(
            username: "trainer.rossi",
            password: "PasswordSicura123",
            firstName: "Mario",
            lastName: "Rossi",
            businessName: "Studio Rossi",
            contactEmail: "mario@example.test",
            phone: "+39 333 000 0000",
            maxClients: 35
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any]
        )

        XCTAssertEqual(object["username"] as? String, "trainer.rossi")
        XCTAssertEqual(object["firstName"] as? String, "Mario")
        XCTAssertEqual(object["maxClients"] as? Int, 35)
        XCTAssertNil(object["role"])
        XCTAssertNil(object["status"])
        XCTAssertNil(object["trainer_id"])
    }

    func testHomeAppointmentPresentationForZeroOneAndFiveItems() {
        XCTAssertEqual(HomeAppointmentsPresentation.visibleCount(total: 0), 0)
        XCTAssertFalse(HomeAppointmentsPresentation.showsViewAll(total: 0))
        XCTAssertEqual(HomeAppointmentsPresentation.visibleCount(total: 1), 1)
        XCTAssertFalse(HomeAppointmentsPresentation.showsViewAll(total: 1))
        XCTAssertEqual(HomeAppointmentsPresentation.visibleCount(total: 5), 3)
        XCTAssertTrue(HomeAppointmentsPresentation.showsViewAll(total: 5))
    }

    func testWorkoutLoadAcceptsItalianDecimalSeparatorAndRejectsInvalidValues() {
        XCTAssertEqual(GMFormat.workoutLoad(from: "62,5"), 62.5)
        XCTAssertEqual(GMFormat.workoutLoad(from: " 65 "), 65)
        XCTAssertNil(GMFormat.workoutLoad(from: "-1"))
        XCTAssertNil(GMFormat.workoutLoad(from: "NaN"))
        XCTAssertNil(GMFormat.workoutLoad(from: "10001"))
    }

    func testWorkoutExerciseResolvesVersionedLoadByWeek() throws {
        let json = #"{"id":"25E857BB-17CE-4850-A456-6F5806EF323B","workout_day_id":"F9876D13-79A2-45DA-B36E-D71799887190","exercise_id":"033531DB-7110-4032-837E-9FD9699CDA24","sets":4,"repetitions":"6-8","load_kg":65,"rest_seconds":150,"rir":2,"notes":null,"exercise_order":1,"method_mode":"fixed","progression_id":null,"progression_snapshot":{},"tempo_override":null,"load_overrides":[{"id":"83386130-9B87-4D48-A28D-4A29799BE122","load_kg":60,"effective_from_week":1,"created_at":"2026-08-12T09:00:00Z"},{"id":"3DE76821-F7DD-4FEA-9FA8-727503408C5A","load_kg":65,"effective_from_week":3,"created_at":"2026-08-26T09:00:00Z"}]}"#
        let exercise = try JSONDecoder().decode(WorkoutExercise.self, from: Data(json.utf8))

        XCTAssertEqual(exercise.resolvedLoad(forWeek: 1), 60)
        XCTAssertEqual(exercise.resolvedLoad(forWeek: 2), 60)
        XCTAssertEqual(exercise.resolvedLoad(forWeek: 3), 65)
        XCTAssertEqual(exercise.resolvedLoad(forWeek: 8), 65)
    }

    func testWorkoutLoadRPCResultUsesCamelCaseResponse() throws {
        let json = #"{"exerciseId":"25E857BB-17CE-4850-A456-6F5806EF323B","loadKg":67.5,"effectiveFromWeek":4}"#
        let result = try JSONDecoder().decode(WorkoutLoadUpdateResult.self, from: Data(json.utf8))

        XCTAssertEqual(result.loadKg, 67.5)
        XCTAssertEqual(result.effectiveFromWeek, 4)
    }

    func testWorkoutLoadRequestTargetsOnlyExerciseInstance() throws {
        let payload = WorkoutLoadUpdatePayload(
            exerciseID: UUID(uuidString: "25E857BB-17CE-4850-A456-6F5806EF323B")!,
            loadKg: 65
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(payload)) as? [String: Any]
        )

        XCTAssertEqual(object["p_exercise_id"] as? String, "25E857BB-17CE-4850-A456-6F5806EF323B")
        XCTAssertEqual(object["p_load_kg"] as? Double, 65)
        XCTAssertNil(object["trainer_id"])
        XCTAssertNil(object["client_id"])
        XCTAssertNil(object["effective_from_week"])
    }

    func testProgressEntryDecodesBodyFatMeasurement() throws {
        let json = #"{"id":"248CEB23-3A7F-4477-8013-306F59FE32AF","client_id":"A57EB7DD-28C8-49DF-B8F1-B09C7D50D148","recorded_at":"2026-08-26","weight_kg":83.2,"measurements":{"body_fat_percent":21.3},"notes":null}"#
        let result = try JSONDecoder().decode(ProgressEntry.self, from: Data(json.utf8))

        XCTAssertEqual(result.weightKg, 83.2)
        XCTAssertEqual(result.measurements?.bodyFatPercent, 21.3)
    }
}
