import SwiftUI

@MainActor
private final class ProfileViewModel: ObservableObject {
    @Published var trainer: TrainerRow?
    @Published var error: String?

    func load(user: GMUser) async {
        guard user.role == .trainer else { return }
        do { trainer = try await GymManagerRepository.shared.trainer(for: user.id) }
        catch { self.error = AppError.userFacing(error, fallback: "Impossibile caricare i dati del Trainer.").localizedDescription }
    }
}

struct ProfileView: View {
    @EnvironmentObject private var authStore: AuthStore
    let user: GMUser
    @StateObject private var model = ProfileViewModel()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: GMSpacing.large) {
                        ZStack {
                            Circle().fill(GMColors.brand.opacity(0.10)).frame(width: 64, height: 64)
                            Text(initials).font(.title2.bold()).foregroundStyle(GMColors.brand)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(user.displayName).font(.headline)
                            Text("@\(user.username)").foregroundStyle(.secondary)
                            GMBadge(text: user.role == .superAdmin ? "Super Admin" : "Trainer")
                        }
                        Spacer()
                        Button(role: .destructive) { Task { await authStore.signOut() } } label: {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                                .font(.title3).frame(width: 42, height: 42)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Esci dall’account")
                    }
                    .padding(.vertical, GMSpacing.small)
                }

                if let trainer = model.trainer {
                    Section("Informazioni Trainer") {
                        LabeledContent("Nome", value: "\(trainer.firstName) \(trainer.lastName)")
                        if let business = trainer.businessName, !business.isEmpty { LabeledContent("Attività", value: business) }
                        if let email = trainer.contactEmail, !email.isEmpty { LabeledContent("Email", value: email) }
                        if let phone = trainer.phone, !phone.isEmpty { LabeledContent("Telefono", value: phone) }
                        LabeledContent("Clienti massimi", value: "\(trainer.maxClients)")
                    }

                    Section("Strumenti Trainer") {
                        NavigationLink {
                            ExerciseLibraryView(user: user)
                        } label: {
                            Label("Libreria esercizi e video", systemImage: "play.rectangle.on.rectangle")
                        }
                    }
                }

                if let error = model.error {
                    Section { Text(error).font(.footnote).foregroundStyle(GMColors.brand) }
                }

                Section("Applicazione") {
                    LabeledContent("Versione", value: appVersion)
                    LabeledContent("Backend", value: "Supabase")
                }
            }
            .navigationTitle("Profilo")
            .gmPageBackground()
            .task { await model.load(user: user) }
        }
    }

    private var initials: String {
        user.displayName.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }
}
