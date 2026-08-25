import SwiftUI

@main
struct GymManagerApp: App {
    @StateObject private var authStore = AuthStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authStore)
                .tint(GMColors.brand)
                .task {
                    await authStore.prepareForLaunch()
                    authStore.start()
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background:
                        authStore.markApplicationBackgrounded()
                    case .active:
                        Task { await authStore.applicationBecameActive() }
                    case .inactive:
                        break
                    @unknown default:
                        break
                    }
                }
        }
    }
}
