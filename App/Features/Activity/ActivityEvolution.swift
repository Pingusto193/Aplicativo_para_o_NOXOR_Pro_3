import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Passos por dia, semana ou mês, com a meta e a comparação com o período anterior.
struct ActivityEvolution: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source

    @State private var period: HistoryPeriod = .week
    @State private var history: ActivityHistory?
    @State private var selection: SeriesBucket?

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let period: HistoryPeriod
        let goals: Goals
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.regular) {
            SectionTitle("Evolução")
            SegmentPicker(
                title: "Período", options: HistoryPeriod.allCases.filter { $0 != .today }, selection: $period,
                label: \.title)
            if let history {
                if history.isEmpty {
                    EmptyMessage(
                        symbol: "calendar", title: "Sem passos neste período",
                        detail: "Escolha um período maior ou sincronize a pulseira.")
                } else {
                    card(history)
                }
            } else {
                SkeletonCards(190)
            }
        }
        .task(
            id: LoadKey(
                day: model.today, revision: source.provider.dataRevision, period: period, goals: settings.goals)
        ) {
            let loaded = try? await source.builder.activity(
                period: period, endingAt: model.today, goals: settings.goals)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.standard) {
                selection = nil
                history = loaded
            }
        }
    }

    private func card(_ history: ActivityHistory) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                readout(history)
                HistoryChart(
                    buckets: history.stepBuckets, range: history.range, size: history.bucketSize, style: .bars,
                    color: Palette.activity,
                    goal: goal,
                    name: "Passos", format: { "\(NumberText.grouped(Int($0.rounded()))) passos" },
                    axisFormat: { NumberText.compact($0) }, selection: $selection)
                ComparisonText(
                    comparison: history.comparison,
                    unavailable: "Ainda não há dias suficientes para comparar com \(history.period.previousTitle)."
                ) { Self.describe($0, period: history.period) }
                Divided()
                FactRow {
                    Fact(label: "Dias na meta", value: "\(history.goalDays) de \(history.days.count)")
                    Fact(
                        label: "Distância por dia",
                        value: history.averageDistance.map {
                            NumberText.distance($0, unit: settings.distanceUnit)
                        } ?? "–", unit: settings.distanceUnit.symbol)
                    Fact(
                        label: "Calorias por dia",
                        value: history.averageEnergy.map { NumberText.grouped(Int($0.rounded())) } ?? "–",
                        unit: "kcal")
                }
                Text("As médias não contam o dia de hoje, que ainda está em andamento.")
                    .font(.caption)
                    .foregroundStyle(Palette.tertiaryText)
                ShowValuesButton(table: table(history))
            }
        }
    }

    private var goal: HistoryChart.Goal? {
        let steps = settings.goals.steps
        guard steps > 0 else { return nil }
        return HistoryChart.Goal(value: Double(steps), label: "Meta de \(NumberText.grouped(steps)) passos")
    }

    @ViewBuilder private func readout(_ history: ActivityHistory) -> some View {
        if let selection {
            ChartReadout(
                label: DateText.range(selection.range), value: NumberText.grouped(Int(selection.average.rounded())),
                unit: "passos", detail: selection.isSingleDay ? nil : "por dia, em \(days(selection))")
        } else {
            ChartReadout(
                label: "Média por dia",
                value: history.averageSteps.map { NumberText.grouped(Int($0.rounded())) } ?? "–", unit: "passos",
                detail: "Total \(NumberText.grouped(history.totalSteps))")
        }
    }

    private func days(_ bucket: SeriesBucket) -> String { NumberText.count(bucket.dayCount, "dia", "dias") }

    private static func describe(_ comparison: PeriodComparison, period: HistoryPeriod) -> String {
        if comparison.direction == .stable { return "Estável em relação \(period.toPreviousTitle)" }
        let steps = NumberText.grouped(Int(abs(comparison.difference).rounded()))
        return
            "\(steps) passos \(comparison.direction == .up ? "a mais" : "a menos") por dia que \(period.inPreviousTitle)"
    }

    private func table(_ history: ActivityHistory) -> ValueTable {
        ValueTable(
            title: "Passos", subtitle: history.period.title,
            rows: history.stepBuckets.reversed().map { bucket in
                ValueTable.Row(
                    label: DateText.range(bucket.range),
                    value: "\(NumberText.grouped(Int(bucket.average.rounded()))) passos",
                    detail: bucket.isSingleDay ? nil : "média por dia, \(days(bucket))")
            })
    }
}
