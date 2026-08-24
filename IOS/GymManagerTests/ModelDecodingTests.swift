import XCTest
@testable import GymManager

final class ModelDecodingTests: XCTestCase {
    func testAdminDashboardUsesEdgeFunctionShape() throws {
        let json = #"{"stats":{"totalTrainers":1,"activeTrainers":1,"onlineTrainers":1,"demoTrainers":1,"totalClients":2,"activeClients":1,"appointmentsToday":3,"activeWorkoutPlans":1,"activeNutritionPlans":1},"trainers":[],"activity":[],"onlineWindowSeconds":120,"generatedAt":"2026-08-24T10:00:00Z"}"#
        let decoded = try JSONDecoder().decode(AdminDashboardData.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.stats.activeClients, 1)
        XCTAssertEqual(decoded.onlineWindowSeconds, 120)
    }
}
