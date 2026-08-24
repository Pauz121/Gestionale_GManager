import SwiftUI

struct TrainerRootView: View {
    let user: GMUser

    var body: some View {
        TabView {
            TrainerHomeView(user: user)
                .tabItem { Label("Home", systemImage: "house.fill") }
            CalendarView(user: user)
                .tabItem { Label("Calendario", systemImage: "calendar") }
            ClientsView(user: user)
                .tabItem { Label("Clienti", systemImage: "person.2.fill") }
            AgendaView(user: user)
                .tabItem { Label("Agenda", systemImage: "checklist") }
            ProfileView(user: user)
                .tabItem { Label("Profilo", systemImage: "person.crop.circle") }
        }
    }
}
