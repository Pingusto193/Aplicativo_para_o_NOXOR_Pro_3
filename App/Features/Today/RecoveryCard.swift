import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Recuperação sem nota inventada: cada sinal ao lado do que é habitual para a própria pessoa.
struct RecoveryCard: View {
    let snapshot: TodaySnapshot
    @State private var showsExplanation = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                switch snapshot.recovery {
                case .learning(let collected, let required): learning(collected, required)
                case .missingLastNight: missing
                case .standings(let standings):
                    ForEach(Array(standings.enumerated()), id: \.element.id) { index, standing in
                        SignalRow(standing: standing).cascade(index)
                    }
                }
                Divided()
                Button {
                    showsExplanation = true
                } label: {
                    Label("Como isto é calculado", systemImage: "info.circle")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showsExplanation) {
            RecoveryExplanation(version: snapshot.recoveryVersion, summary: snapshot.recoverySummary)
        }
    }

    private func learning(_ collected: Int, _ required: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Aprendendo o seu habitual").font(.body.weight(.semibold))
            Text(
                "Com \(required) noites registradas, o app passa a comparar HRV, FC de repouso e sono com o seu próprio histórico."
            )
            .font(.subheadline)
            .foregroundStyle(Palette.secondaryText)
            LevelBar(fraction: Double(collected) / Double(max(1, required)), color: Palette.accent)
            Text("\(collected) de \(required) noites")
                .font(.footnote)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    private var missing: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Sem dados da última noite").font(.body.weight(.semibold))
            Text("A comparação volta a aparecer quando a pulseira registrar uma noite de sono.")
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
        }
    }
}

private struct SignalRow: View {
    let standing: SignalStanding
    @Environment(\.dynamicTypeSize) private var typeSize

    private var color: Color {
        switch standing.signal {
        case .heartRateVariability: Palette.variability
        case .restingHeartRate: Palette.heart
        case .sleepDuration: Palette.sleep
        }
    }

    private func text(_ value: Double) -> String {
        switch standing.signal {
        case .heartRateVariability: "\(Int(value.rounded())) ms"
        case .restingHeartRate: "\(Int(value.rounded())) bpm"
        case .sleepDuration: DurationText.minutes(value)
        }
    }

    private var symbol: String {
        switch standing.position {
        case .below: "arrow.down"
        case .typical: "equal"
        case .above: "arrow.up"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(standing.signal.title)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                Spacer()
                RollingText(text(standing.value)).font(.body.weight(.semibold))
            }
            BaselineGauge(standing: standing, color: color)
            comparison
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }

    /// Lado a lado; com letras grandes, um embaixo do outro, para nada ser cortado.
    @ViewBuilder private var comparison: some View {
        let position = Label(standing.position.label.capitalizedFirst, systemImage: symbol)
            .labelStyle(.titleAndIcon)
        let habitual = Text(
            "Habitual \(text(standing.baseline.typicalRange.lowerBound)) a \(text(standing.baseline.typicalRange.upperBound))"
        )
        if typeSize >= .xxxLarge {
            VStack(alignment: .leading, spacing: 2) {
                position
                habitual
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                position
                Spacer()
                habitual
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

private struct RecoveryExplanation: View {
    let version: String
    let summary: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Page {
                paragraph("O que mostra", summary)
                paragraph(
                    "Faixa habitual",
                    "É a sua mediana mais ou menos a variação normal dos seus dias. Metade da barra colorida fica de cada lado do seu centro."
                )
                paragraph(
                    "Por que não há uma nota",
                    "Resumir a recuperação em um percentual exigiria uma fórmula validada, e a pulseira não oferece uma. O app mostra os sinais separados para você tirar as suas conclusões."
                )
                paragraph(
                    "O que não é",
                    "Não é avaliação médica. Estimativas de pulseiras variam com o ajuste no pulso, a temperatura e o movimento."
                )
                Text("Modelo \(version)")
                    .font(.footnote)
                    .foregroundStyle(Palette.tertiaryText)
            }
            .navigationTitle("Recuperação")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fechar") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func paragraph(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text).font(.body).foregroundStyle(Palette.secondaryText)
        }
        .reveal()
    }
}
