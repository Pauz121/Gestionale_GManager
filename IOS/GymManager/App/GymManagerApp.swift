import SwiftUI

@main
struct GymManagerApp: App {
    @StateObject private var authStore = AuthStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(authStore)
                .tint(GMColors.brand)
                .task {
                    authStore.start()
                }
        }
    }
}
