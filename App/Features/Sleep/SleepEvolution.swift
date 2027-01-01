import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Evolução do sono em 7, 30, 90 dias e 1 ano, e a regularidade dos horários.
struct SleepEvolution: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source

    @State private var period: HistoryPeriod = .week
    @State private var history: SleepHistory?
    @State private var selection: SeriesBucket?

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let period: HistoryPeriod
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.regular) {
            SectionTitle("Evolução")
            SegmentPicker(
                title: "Período", options: HistoryPeriod.allCases.filter { $0 != .today }, selection: $period,
                label: \.title)
            if let history {
                if history.nights.isEmpty {
                    EmptyMessage(
                        symbol: "calendar", title: "Sem noites neste período",
                        detail: "Escolha um período maior ou sincronize a pulseira.")
                } else {
                    evolutionCard(history)
                }
                regularityCard(history)
            } else {
                SkeletonCards(190, 200)
            }
        }
        .task(id: LoadKey(day: model.today, revision: source.provider.dataRevision, period: period)) {
            let loaded = try? await source.builder.sleep(period: period, endingAt: model.today)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.standard) {
                selection = nil
                history = loaded
            }
        }
    }

    // MARK: Evolução

    private func evolutionCard(_ history: SleepHistory) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                readout(history)
                HistoryChart(
                    buckets: history.buckets, range: history.range, size: history.bucketSize, style: .bars,
                    color: Palette.sleep,
                    goal: .init(
                        value: Double(settings.goals.sleepMinutes),
                        label: "Meta de \(DurationText.minutes(Double(settings.goals.sleepMinutes)))"),
                    name: "Sono", format: { DurationText.minutes($0) },
                    axis: .hours, axisFormat: { "\(Int($0) / 60)h" }, selection: $selection)
                ComparisonText(
                    comparison: history.comparison,
                    unavailable: "Ainda não há noites suficientes para comparar com \(history.period.previousTitle)."
                ) { comparison in
                    if comparison.direction == .stable {
                        return "Igual \(history.period.toPreviousTitle)"
                    }
                    let minutes = DurationText.minutes(abs(comparison.difference))
                    return
                        "\(minutes) \(comparison.direction == .up ? "a mais" : "a menos") por noite que \(history.period.inPreviousTitle)"
                }
                stageAverages(history)
                ShowValuesButton(table: table(history))
            }
        }
    }

    @ViewBuilder private func readout(_ history: SleepHistory) -> some View {
        if let selection {
            ChartReadout(
                label: DateText.range(selection.range), value: DurationText.minutes(selection.average),
                detail: selection.isSingleDay ? nil : "média de \(nights(selection.dayCount))")
        } else {
            ChartReadout(
                label: "Média por noite", value: history.averageMinutes.map { DurationText.minutes($0) } ?? "–",
                detail: nights(history.nights.count))
        }
    }

    private func nights(_ count: Int) -> String { NumberText.count(count, "noite", "noites") }

    private func stageAverages(_ history: SleepHistory) -> some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            ForEach([SleepStage.deep, .rem, .light], id: \.self) { stage in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        LegendKey(shape: .dot, color: stage.color)
                        Text(stage.title).font(.caption).foregroundStyle(Palette.secondaryText)
                    }
                    RollingText(history.averageStageMinutes[stage].map { DurationText.minutes($0) } ?? "–")
                        .font(.subheadline.weight(.semibold))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Média de sono \(stage.title)")
            }
        }
    }

    private func table(_ history: SleepHistory) -> ValueTable {
        ValueTable(
            title: "Sono", subtitle: "Tempo dormindo · \(history.period.title)",
            rows: history.buckets.reversed().map { bucket in
                ValueTable.Row(
                    label: DateText.range(bucket.range), value: DurationText.minutes(bucket.average),
                    detail: bucket.isSingleDay ? nil : "média de \(nights(bucket.dayCount))")
            })
    }

    // MARK: Regularidade

    private func regularityCard(_ history: SleepHistory) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                Text("Regularidade").font(Typography.section)
                if let regularity = history.regularity {
                    ChartReadout(
                        label: "Variação dos horários em \(regularity.nightCount) noites",
                        value: "± \(DurationText.minutes(regularity.deviation))", detail: regularity.rating.label)
                    SleepScheduleChart(
                        nights: history.regularityNights,
                        range: DayRange(endingAt: model.today, count: SleepRegularity.windowDays),
                        regularity: regularity, highlighted: model.today)
                    Text(
                        "Desvio-padrão dos horários de dormir e acordar em 14 dias. Até 30 min, muito regular; até 1h, regular. É uma convenção do app, não um critério médico."
                    )
                    .font(.caption)
                    .foregroundStyle(Palette.tertiaryText)
                } else {
                    Text(
                        "São necessárias \(SleepRegularity.minimumNights) noites nos últimos 14 dias. Até agora: \(history.regularityNights.count)."
                    )
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                }
            }
        }
    }
}
