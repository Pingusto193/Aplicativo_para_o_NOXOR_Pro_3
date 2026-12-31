import BandDemo
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case today = "hoje"
    case sleep = "sono"
    case health = "saude"
    case activity = "atividade"
    case profile = "perfil"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Hoje"
        case .sleep: "Sono"
        case .health: "Saúde"
        case .activity: "Atividade"
        case .profile: "Perfil"
        }
    }

    var symbol: String {
        switch self {
        case .today: "smallcircle.filled.circle"
        case .sleep: "moon.fill"
        case .health: "heart.fill"
        case .activity: "figure.walk"
        case .profile: "person.fill"
        }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Fora das abas, para continuar visível em qualquer tela da demonstração.
            if let scenario = source.scenario { DemoBanner(scenario: scenario) }
            TabView(selection: $model.tab) {
                ForEach(AppTab.allCases) { tab in
                    screen(for: tab)
                        .tabItem { Label(tab.title, systemImage: tab.symbol) }
                        .tag(tab)
                }
            }
        }
    }

    @ViewBuilder private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .today: TodayView()
        case .sleep: SleepView()
        case .health: HealthView()
        case .activity: ActivityView()
        case .profile: ProfileView()
        }
    }
}

/// Faixa permanente do modo demonstração.
struct DemoBanner: View {
    @Environment(AppModel.self) private var model
    let scenario: DemoScenario

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: "theatermasks.fill")
                .accessibilityHidden(true)
            Text("Dados demonstrativos")
                .fontWeight(.semibold)
            Text(scenario.title)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
            Spacer(minLength: Spacing.small)
            Button("Sair") { withAnimation { model.leaveDemo() } }
                .fontWeight(.semibold)
                .accessibilityLabel("Sair da demonstração")
                .accessibilityIdentifier("sair-demonstracao")
        }
        .font(.footnote)
        .foregroundStyle(Palette.text)
        .padding(.horizontal, Spacing.page)
        .padding(.vertical, 9)
        .background {
            Palette.demo.ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) { Palette.hairline.frame(height: 1) }
        .accessibilityElement(children: .contain)
    }
}
