import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var authStore: AuthStore
    @State private var username = ""
    @State private var password = ""
    @State private var showPassword = false
    @FocusState private var focusedField: Field?

    private enum Field { case username, password }

    var body: some View {
        ScrollView {
            VStack(spacing: GMSpacing.xLarge) {
                Spacer(minLength: 28)
                Image("GymManagerLogo")
                    .resizable().scaledToFit().frame(width: 124, height: 124)
                    .accessibilityLabel("GymManager")
                VStack(spacing: 5) {
                    Text("GymManager").font(GMTypography.pageTitle)
                    Text("Il tuo lavoro, sempre con te.").foregroundStyle(.secondary)
                }

                GMCard {
                    VStack(alignment: .leading, spacing: GMSpacing.large) {
                        Text("Bentornato").font(GMTypography.sectionTitle)
                        Text("Accedi con le stesse credenziali del gestionale Desktop.")
                            .font(.subheadline).foregroundStyle(.secondary)

                        TextField("Username", text: $username)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .username)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .password }
                            .padding().background(GMColors.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: GMRadius.input))

                        HStack {
                            Group {
                                if showPassword {
                                    TextField("Password", text: $password)
                                } else {
                                    SecureField("Password", text: $password)
                                }
                            }
                            .textContentType(.password)
                            .focused($focusedField, equals: .password)
                            .submitLabel(.go)
                            .onSubmit { authenticate() }
                            Button { showPassword.toggle() } label: {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(showPassword ? "Nascondi password" : "Mostra password")
                        }
                        .padding(.leading).background(GMColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: GMRadius.input))

                        if let loginError = authStore.loginError {
                            Label(loginError, systemImage: "exclamationmark.circle")
                                .font(.footnote).foregroundStyle(GMColors.brand)
                                .accessibilityLabel("Errore: \(loginError)")
                        }

                        Button(action: authenticate) {
                            if authStore.isSubmitting { ProgressView().tint(.white) } else { Text("ACCEDI") }
                        }
                        .buttonStyle(GMPrimaryButtonStyle())
                        .disabled(authStore.isSubmitting)
                    }
                }
                Text("Dati protetti · Nessuna password viene salvata dall’app")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(GMSpacing.xLarge)
        }
        .background(
            LinearGradient(colors: [GMColors.canvas, GMColors.brand.opacity(0.06)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
    }

    private func authenticate() {
        Task { await authStore.signIn(username: username, password: password) }
    }
}
