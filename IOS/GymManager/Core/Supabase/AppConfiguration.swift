import Foundation

struct AppConfiguration: Sendable {
    let supabaseURL: URL
    let publishableKey: String

    static func load(bundle: Bundle = .main) throws -> AppConfiguration {
        guard
            let rawURL = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
            let url = URL(string: rawURL),
            url.scheme == "https",
            let key = bundle.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String,
            key.hasPrefix("sb_publishable_") || key.hasPrefix("eyJ")
        else {
            throw AppError.configuration
        }
        return AppConfiguration(supabaseURL: url, publishableKey: key)
    }
}

