import Foundation

enum AuthIdentity {
    static func email(for username: String) -> String {
        let normalized = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.contains("@") ? normalized : "\(normalized)@accounts.gestionale.invalid"
    }
}
