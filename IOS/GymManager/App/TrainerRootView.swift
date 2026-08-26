import SwiftUI

enum TrainerTab: Hashable {
    case home, calendar, clients, agenda, profile
}

struct TrainerRootView: View {
    let user: GMUser
    @State private var selectedTab: TrainerTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            TrainerHomeView(user: user, selectedTab: $selectedTab)
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(TrainerTab.home)
            CalendarView(user: user)
                .tabItem { Label("Calendario", systemImage: "calendar") }
                .tag(TrainerTab.calendar)
            ClientsView(user: user)
                .tabItem { Label("Clienti", systemImage: "person.2.fill") }
                .tag(TrainerTab.clients)
            AgendaView(user: user)
                .tabItem { Label("Agenda", systemImage: "checklist") }
                .tag(TrainerTab.agenda)
            ProfileView(user: user)
                .tabItem { Label("Profilo", systemImage: "person.crop.circle") }
                .tag(TrainerTab.profile)
        }
    }
}
