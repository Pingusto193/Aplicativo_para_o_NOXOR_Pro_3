import BandDemo
import SwiftUI

/// Escolha do cenário fictício. Nada daqui toca nos dados reais.
struct DemoView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source
    /// O cenário que está sendo montado.
    @State private var chosen: DemoScenario?

    var body: some View {
        SettingsList {
            Section {
                ForEach(DemoScenario.allCases) { scenario in
                    Button {
                        chosen = scenario
                        Task { await model.startDemo(scenario) }
                    } label: {
                        row(scenario)
                    }
                    .disabled(model.isPreparingDemo)
                    .accessibilityIdentifier("cenario-\(scenario.rawValue)")
                }
            } header: {
                Text("Cenários")
            } footer: {
                Text(
                    "Os dados são inventados e ficam em um banco separado, só na memória. Uma faixa no alto da tela avisa enquanto a demonstração estiver ligada. A sua pulseira continua sincronizando com os dados reais."
                )
            }
            if source.isDemo {
                Section {
                    Button("Sair da demonstração") { withAnimation { model.leaveDemo() } }
                        .foregroundStyle(Palette.accent)
                }
            }
        }
        .navigationTitle("Modo demonstração")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ scenario: DemoScenario) -> some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: scenario.symbolName)
                .bouncesOnReveal()
                .foregroundStyle(Palette.secondaryText)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(scenario.title).foregroundStyle(Palette.text)
                Text(scenario.summary).font(.footnote).foregroundStyle(Palette.secondaryText)
            }
            Spacer(minLength: Spacing.small)
            if model.isPreparingDemo, chosen == scenario {
                DaySpinner(size: 20)
            } else if source.scenario == scenario {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel("Em uso")
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .reveal(.slide)
    }
}
