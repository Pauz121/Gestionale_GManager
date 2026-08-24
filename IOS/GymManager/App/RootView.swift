import SwiftUI

struct RootView: View {
    @EnvironmentObject private var authStore: AuthStore

    var body: some View {
        Group {
            switch authStore.state {
            case .loading:
                LaunchView()
            case .signedOut:
                LoginView()
            case .authenticated(let user):
                switch user.role {
                case .trainer:
                    TrainerRootView(user: user)
                case .superAdmin:
                    SuperAdminRootView(user: user)
                case .client:
                    AccessDeniedView(message: "L’app iOS è riservata a Trainer e Super Admin.")
                }
            case .inactive(let user):
                InactiveAccountView(user: user)
            case .failure(let message):
                SessionFailureView(message: message)
            }
        }
        .preferredColorScheme(.light)
    }
}

private struct SessionFailureView: View {
    @EnvironmentObject private var authStore: AuthStore
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Connessione non disponibile", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Riprova") { Task { await authStore.restoreSession() } }
                .buttonStyle(.borderedProminent).tint(GMColors.brand)
            Button("Esci") { Task { await authStore.signOut() } }
        }
    }
}

private struct LaunchView: View {
    var body: some View {
        ZStack {
            GMColors.ink.ignoresSafeArea()
            VStack(spacing: GMSpacing.large) {
                Image("GymManagerLogo")
                    .resizable().scaledToFit().frame(width: 118, height: 118)
                    .accessibilityLabel("GymManager")
                ProgressView().tint(.white)
            }
        }
    }
}

private struct InactiveAccountView: View {
    @EnvironmentObject private var authStore: AuthStore
    let user: GMUser

    var body: some View {
        ContentUnavailableView {
            Label("Account in attesa", systemImage: "hourglass")
        } description: {
            Text("Ciao \(user.displayName). Il Super Admin deve attivare il tuo account prima di poter usare GymManager.")
        } actions: {
            Button("Esci") { Task { await authStore.signOut() } }
                .buttonStyle(.borderedProminent).tint(GMColors.brand)
        }
    }
}

private struct AccessDeniedView: View {
    @EnvironmentObject private var authStore: AuthStore
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Accesso non disponibile", systemImage: "lock.shield")
        } description: {
            Text(message)
        } actions: {
            Button("Torna al login") { Task { await authStore.signOut() } }
                .buttonStyle(.borderedProminent).tint(GMColors.brand)
        }
    }
}
