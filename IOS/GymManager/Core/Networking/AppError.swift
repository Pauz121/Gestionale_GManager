import Foundation

enum AppError: LocalizedError, Equatable {
    case configuration
    case authentication(String)
    case accountInactive
    case permissionDenied
    case network
    case validation(String)
    case storage(String)
    case backend(String)
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .configuration:
            return "Configurazione dell’app non valida."
        case .authentication(let message), .validation(let message), .storage(let message),
             .backend(let message), .unavailable(let message):
            return message
        case .accountInactive:
            return "Il tuo account non è ancora attivo. Contatta il Super Admin."
        case .permissionDenied:
            return "Non hai i permessi necessari per questa operazione."
        case .network:
            return "Connessione assente o servizio non raggiungibile. Riprova."
        }
    }

    static func userFacing(_ error: Error, fallback: String) -> AppError {
        if let appError = error as? AppError { return appError }
        let description = error.localizedDescription.lowercased()
        if description.contains("network") || description.contains("offline") || description.contains("internet") {
            return .network
        }
        if description.contains("permission") || description.contains("policy") || description.contains("403") {
            return .permissionDenied
        }
        return .backend(fallback)
    }
}

