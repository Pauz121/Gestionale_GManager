import XCTest
@testable import GymManager

final class AuthIdentityTests: XCTestCase {
    func testUsernameUsesDesktopSyntheticEmailConvention() {
        XCTAssertEqual(AuthIdentity.email(for: " Trainer.Demo "), "trainer.demo@accounts.gestionale.invalid")
    }

    func testEmailIdentifierIsPreservedAndNormalized() {
        XCTAssertEqual(AuthIdentity.email(for: "TRAINER@DEMO.LOCAL"), "trainer@demo.local")
    }
}
