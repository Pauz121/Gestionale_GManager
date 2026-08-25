import Combine
import Foundation
import Supabase

@MainActor
final class AuthStore: ObservableObject {
    enum State: Equatable {
        case loading
        case signedOut
        case authenticated(GMUser)
        case inactive(GMUser)
        case failure(String)
    }

    @Published private(set) var state: State = .loading
    @Published var isSubmitting = false
    @Published var loginError: String?

    private let auth: AuthClient
    private let repository: GymManagerRepository
    private var listenerTask: Task<Void, Never>?
    private var presenceTask: Task<Void, Never>?
    private let backgroundDateKey = "gymmanager.auth.lastBackgroundDate"
    private let backgroundGracePeriod: TimeInterval = 5 * 60

    init(
        auth: AuthClient = SupabaseProvider.client.auth,
        repository: GymManagerRepository = .shared
    ) {
        self.auth = auth
        self.repository = repository
    }

    func start() {
        guard listenerTask == nil else { return }
        listenerTask = Task { [weak self] in
            guard let self else { return }
            for await (_, session) in auth.authStateChanges {
                guard !Task.isCancelled else { return }
                if let session {
                    await resolve(userID: session.user.id)
                } else {
                    presenceTask?.cancel()
                    presenceTask = nil
                    repository.clearSessionCache()
                    state = .signedOut
                }
            }
        }
    }

    func prepareForLaunch() async {
        await expireBackgroundSessionIfNeeded()
    }

    func markApplicationBackgrounded() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: backgroundDateKey)
    }

    func applicationBecameActive() async {
        await expireBackgroundSessionIfNeeded()
    }

    func restoreSession() async {
        state = .loading
        do {
            let session = try await auth.session
            await resolve(userID: session.user.id)
        } catch {
            state = .signedOut
        }
    }

    func signIn(username: String, password: String) async {
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanUsername.isEmpty, !password.isEmpty else {
            loginError = "Inserisci username e password."
            return
        }
        let email = AuthIdentity.email(for: cleanUsername)
        isSubmitting = true
        loginError = nil
        defer { isSubmitting = false }
        do {
            let response = try await auth.signIn(email: email, password: password)
            UserDefaults.standard.removeObject(forKey: backgroundDateKey)
            await resolve(userID: response.user.id)
        } catch {
            loginError = "Credenziali non valide oppure servizio non raggiungibile."
        }
    }

    func signOut() async {
        presenceTask?.cancel()
        presenceTask = nil
        do {
            try await auth.signOut(scope: .local)
        } catch {
            #if DEBUG
            print("Logout locale dopo errore remoto: \(error.localizedDescription)")
            #endif
        }
        repository.clearSessionCache()
        UserDefaults.standard.removeObject(forKey: backgroundDateKey)
        state = .signedOut
    }

    private func expireBackgroundSessionIfNeeded() async {
        let defaults = UserDefaults.standard
        guard let timestamp = defaults.object(forKey: backgroundDateKey) as? Double else { return }
        defaults.removeObject(forKey: backgroundDateKey)
        guard Date().timeIntervalSince1970 - timestamp >= backgroundGracePeriod else { return }
        await signOut()
    }

    private func resolve(userID: UUID) async {
        do {
            let user = try await repository.profile(for: userID).user
            guard user.role == .trainer || user.role == .superAdmin else {
                state = .failure("Questo ruolo non è supportato dall’app iOS.")
                return
            }
            if user.isActive {
                state = .authenticated(user)
                await repository.heartbeat(event: "login")
                startPresenceLoop()
            } else {
                state = .inactive(user)
            }
        } catch {
            state = .failure(AppError.userFacing(error, fallback: "Impossibile verificare il profilo.").localizedDescription)
        }
    }

    private func startPresenceLoop() {
        guard presenceTask == nil else { return }
        presenceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled, let self else { return }
                await repository.heartbeat(event: "heartbeat")
            }
        }
    }
}
