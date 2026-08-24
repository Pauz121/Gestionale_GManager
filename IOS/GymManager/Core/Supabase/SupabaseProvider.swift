import Foundation
import Supabase

enum SupabaseProvider {
    static let client: SupabaseClient = {
        do {
            let configuration = try AppConfiguration.load()
            return SupabaseClient(
                supabaseURL: configuration.supabaseURL,
                supabaseKey: configuration.publishableKey,
                options: SupabaseClientOptions(
                    auth: .init(
                        storage: KeychainLocalStorage(service: "com.gymmanager.ios.auth")
                    ),
                    global: .init(
                        headers: ["x-client-info": "gymmanager-ios/1.0.0"]
                    )
                )
            )
        } catch {
            preconditionFailure("Configurazione Supabase mancante o non valida.")
        }
    }()
}

