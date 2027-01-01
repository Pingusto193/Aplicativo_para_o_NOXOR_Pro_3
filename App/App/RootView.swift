import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var curtain: OpeningView.Curtain

    init(showsOpening: Bool) {
        _curtain = State(initialValue: showsOpening ? .closed : .gone)
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            content
                .environment(\.isStageOpen, curtain != .closed)
                .accessibilityHidden(curtain == .closed)
            if curtain != .gone {
                OpeningView(isReady: screen != Self.startingScreen, curtain: $curtain)
            }
        }
        // Toda troca de tela inteira é animada, venha de onde vier.
        .animation(Motion.standard, value: screen)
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

    private static let startingScreen = "abrindo"

    /// Nome da tela inteira em cena.
    private var screen: String {
        switch model.phase {
        case .starting: Self.startingScreen
        case .welcome: "boas-vindas"
        case .ready(let source): source.id.uuidString
        case .failed: "falha"
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .starting:
            DaySpinner(size: 48)
                .transition(.opacity)
        case .welcome:
            WelcomeView()
                .transition(Self.approaching)
        case .ready(let source):
            MainView()
                .environment(source)
                .environment(source.band)
                // Trocar entre real e demonstração descarta todo o estado das telas.
                .id(source.id)
                .transition(Self.approaching)
        case .failed(let message):
            StartupFailureView(message: message)
                .transition(Self.approaching)
        }
    }

    /// A tela nova se aproxima enquanto a anterior some.
    private static var approaching: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)), removal: .opacity)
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
