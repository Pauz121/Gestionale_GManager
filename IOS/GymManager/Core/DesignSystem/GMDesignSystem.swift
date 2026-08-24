import SwiftUI

enum GMColors {
    static let brand = Color(red: 0.89, green: 0.02, blue: 0.01)
    static let brandDark = Color(red: 0.68, green: 0.02, blue: 0.01)
    static let ink = Color(red: 0.08, green: 0.08, blue: 0.09)
    static let secondaryText = Color(red: 0.36, green: 0.37, blue: 0.40)
    static let canvas = Color(red: 0.96, green: 0.97, blue: 0.98)
    static let surface = Color(uiColor: .secondarySystemBackground)
    static let line = Color(uiColor: .separator).opacity(0.42)
    static let success = Color(red: 0.05, green: 0.55, blue: 0.28)
    static let warning = Color(red: 0.86, green: 0.48, blue: 0.02)
    static let info = Color(red: 0.10, green: 0.40, blue: 0.78)
}

enum GMSpacing {
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let xLarge: CGFloat = 24
    static let section: CGFloat = 32
}

enum GMRadius {
    static let input: CGFloat = 12
    static let card: CGFloat = 16
    static let modal: CGFloat = 20
}

enum GMTypography {
    static let pageTitle = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let sectionTitle = Font.system(.title3, design: .rounded, weight: .bold)
    static let cardTitle = Font.system(.headline, design: .rounded, weight: .semibold)
    static let caption = Font.system(.caption, design: .rounded, weight: .medium)
}

struct GMCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(GMSpacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: GMRadius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: GMRadius.card, style: .continuous)
                    .stroke(GMColors.line, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.05), radius: 12, y: 5)
    }
}

struct GMPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(configuration.isPressed ? GMColors.brandDark : GMColors.brand)
            .clipShape(RoundedRectangle(cornerRadius: GMRadius.input, style: .continuous))
            .opacity(configuration.isPressed ? 0.88 : 1)
    }
}

struct GMSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(GMColors.ink)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Color(uiColor: .systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: GMRadius.input, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: GMRadius.input, style: .continuous)
                    .stroke(GMColors.line, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct GMBadge: View {
    let text: String
    var tint = GMColors.brand

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(tint.opacity(0.10))
            .clipShape(Capsule())
            .accessibilityLabel(text)
    }
}

struct GMSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(GMTypography.sectionTitle)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GMEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(message))
            .frame(maxWidth: .infinity, minHeight: 220)
    }
}

struct GMLoadingView: View {
    var message = "Caricamento…"
    var body: some View {
        VStack(spacing: GMSpacing.medium) {
            ProgressView().tint(GMColors.brand)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .accessibilityElement(children: .combine)
    }
}

struct GMErrorView: View {
    let message: String
    let retry: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label("Qualcosa non ha funzionato", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            if let retry {
                Button("Riprova", action: retry).buttonStyle(.borderedProminent).tint(GMColors.brand)
            }
        }
    }
}

struct GMAsyncContent<Value, Content: View, Empty: View>: View {
    let value: Value?
    let isLoading: Bool
    let error: String?
    let retry: () -> Void
    let content: (Value) -> Content
    let empty: () -> Empty

    init(
        value: Value?,
        isLoading: Bool,
        error: String?,
        retry: @escaping () -> Void,
        @ViewBuilder content: @escaping (Value) -> Content,
        @ViewBuilder empty: @escaping () -> Empty
    ) {
        self.value = value
        self.isLoading = isLoading
        self.error = error
        self.retry = retry
        self.content = content
        self.empty = empty
    }

    var body: some View {
        if isLoading && value == nil {
            GMLoadingView()
        } else if let value {
            content(value)
        } else if let error {
            GMErrorView(message: error, retry: retry)
        } else {
            empty()
        }
    }
}

extension View {
    func gmPageBackground() -> some View {
        scrollContentBackground(.hidden).background(GMColors.canvas.ignoresSafeArea())
    }
}

#Preview("Design system") {
    ScrollView {
        VStack(spacing: GMSpacing.large) {
            GMCard {
                GMSectionHeader(title: "GymManager", subtitle: "Componenti mobile condivisi")
            }
            HStack {
                GMBadge(text: "Attivo", tint: GMColors.success)
                GMBadge(text: "In scadenza", tint: GMColors.warning)
                GMBadge(text: "Priorità alta")
            }
            Button("Azione principale") {}
                .buttonStyle(GMPrimaryButtonStyle())
            Button("Azione secondaria") {}
                .buttonStyle(GMSecondaryButtonStyle())
            GMEmptyState(symbol: "calendar", title: "Nessun appuntamento", message: "La giornata è libera.")
        }
        .padding()
    }
    .background(GMColors.canvas)
}
