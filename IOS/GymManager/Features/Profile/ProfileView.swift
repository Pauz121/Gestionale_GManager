import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var authStore: AuthStore
    let user: GMUser

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: GMSpacing.large) {
                        ZStack {
                            Circle().fill(GMColors.brand.opacity(0.10)).frame(width: 64, height: 64)
                            Text(user.displayName.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
                                .font(.title2.bold()).foregroundStyle(GMColors.brand)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(user.displayName).font(.headline)
                            Text("@\(user.username)").foregroundStyle(.secondary)
                            GMBadge(text: user.role == .superAdmin ? "Super Admin" : "Trainer")
                        }
                    }
                    .padding(.vertical, GMSpacing.small)
                }
                Section("Applicazione") {
                    LabeledContent("Versione", value: "1.0.0")
                    LabeledContent("Backend", value: "Supabase")
                }
                Section {
                    Button(role: .destructive) { Task { await authStore.signOut() } } label: {
                        Label("Esci dall’account", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .navigationTitle("Profilo")
            .gmPageBackground()
        }
    }
}
