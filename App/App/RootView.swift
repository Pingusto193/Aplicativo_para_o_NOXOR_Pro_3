import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            content
        }
        .tint(Palette.accent)
        .preferredColorScheme(model.settings.appearance.colorScheme)
        // O app é em português; datas e números do sistema acompanham.
        .environment(\.locale, Locale(identifier: "pt_BR"))
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { model.becameActive() }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
        ) { _ in model.refreshToday() }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .starting:
            ProgressView()
                .controlSize(.large)
                .accessibilityLabel("Abrindo")
        case .welcome:
            WelcomeView()
                .transition(.opacity)
        case .ready(let source):
            MainView()
                .environment(source)
                .environment(source.band)
                // Trocar entre real e demonstração descarta todo o estado das telas.
                .id(source.id)
                .transition(.opacity)
        case .failed(let message):
            StartupFailureView(message: message)
        }
    }
}

private struct StartupFailureView: View {
    @Environment(AppModel.self) private var model
    let message: String

    var body: some View {
        VStack(spacing: Spacing.large) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 44))
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text("Algo impediu o app de abrir").font(Typography.section)
            Text(message)
                .font(.callout)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
            Button("Tentar de novo") { model.start() }
                .buttonStyle(.primaryAction)
        }
        .padding(Spacing.extraLarge)
    }
}
