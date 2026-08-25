import SwiftUI

struct SuperAdminRootView: View {
    let user: GMUser

    var body: some View {
        TabView {
            AdminDashboardView()
                .tabItem { Label("Dashboard", systemImage: "chart.bar.fill") }
            AdminTrainersView()
                .tabItem { Label("Trainer", systemImage: "person.3.fill") }
            AdminActivitiesView()
                .tabItem { Label("Attività", systemImage: "clock.arrow.circlepath") }
            ProfileView(user: user)
                .tabItem { Label("Profilo", systemImage: "person.crop.circle") }
        }
    }
}
