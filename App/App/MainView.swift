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
                        .countsVisits(isSelected: model.tab == tab)
                        .tabItem { Label(tab.title, systemImage: tab.symbol) }
                        .tag(tab)
                }
            }
        }
        .sheet(isPresented: $model.isConnecting) { ConnectView() }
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
    @Environment(\.isStageOpen) private var isStageOpen
    @State private var hasAppeared = false
    let scenario: DemoScenario

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: "theatermasks.fill")
                .symbolEffect(.bounce, value: hasAppeared && isStageOpen)
                .accessibilityHidden(true)
            // O nome do cenário sai antes de o aviso quebrar no meio de uma palavra.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.small) {
                    notice
                    scenarioName
                }
                VStack(alignment: .leading, spacing: 0) {
                    notice
                    scenarioName
                }
                notice
            }
            Spacer(minLength: Spacing.small)
            Button {
                withAnimation { model.leaveDemo() }
            } label: {
                Text("Sair")
                    .fontWeight(.semibold)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(.rect)
            }
            // A área de toque passa da linha de texto sem aumentar a faixa.
            .padding(.vertical, -14)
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
        .onAppear { hasAppeared = true }
        .accessibilityElement(children: .contain)
    }

    private var notice: some View { Text("Dados demonstrativos").fontWeight(.semibold) }

    private var scenarioName: some View {
        Text(scenario.title).foregroundStyle(Palette.secondaryText)
    }
}
