import BandAnalytics
import BandCore
import BandDashboard
import Charts
import SwiftUI

/// Evolução por dia, semana ou mês, com leitura por toque.
///
/// - `bars`: totais que partem do zero (sono, passos), com linha de meta.
/// - `ranges`: mínima a máxima em cada período, com a média em destaque (FC, HRV, SpO₂, estresse).
struct HistoryChart: View {
    enum Style: Equatable {
        case bars
        case ranges
    }

    struct Goal: Equatable {
        let value: Double
        let label: String
    }

    let buckets: [SeriesBucket]
    let range: DayRange
    let size: BucketSize
    let style: Style
    let color: Color
    var goal: Goal?
    /// Nome da grandeza, para o VoiceOver.
    let name: String
    let format: (Double) -> String
    /// Rótulo curto do eixo vertical; por padrão, o mesmo do valor.
    var axisFormat: ((Double) -> String)?
    @Binding var selection: SeriesBucket?

    private static let height: CGFloat = 190
    private static let axisWidth: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            GeometryReader { proxy in
                chart(barWidth: barWidth(in: proxy.size.width - Self.axisWidth))
            }
            .frame(height: Self.height)
            // Fora do gráfico: dentro dele o texto cairia em cima das barras.
            if let goal {
                HStack(spacing: 6) {
                    LegendKey(shape: .dashes, color: Palette.secondaryText)
                    Text(goal.label).font(.caption).foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .inspectionFeedback(selection?.id)
        .chartTextSize()
    }

    /// Barras finas: no máximo 22 pt, deixando ar entre os períodos.
    private func barWidth(in width: CGFloat) -> CGFloat {
        let daysPerBucket: CGFloat =
            switch size {
            case .day: 1
            case .week: 7
            case .month: 30.4
            }
        let slot = width / CGFloat(range.count) * daysPerBucket
        return min(22, max(3, slot * 0.62))
    }

    private var xDomain: ClosedRange<Double> {
        (Double(range.first.daysSinceEpoch) - 0.6)...(Double(range.last.daysSinceEpoch) + 0.6)
    }

    private var yDomain: ClosedRange<Double> {
        let highest = max(buckets.map(\.maximum).max() ?? 1, goal?.value ?? 0)
        switch style {
        case .bars:
            return 0...max(1, max(buckets.map(\.average).max() ?? 1, goal?.value ?? 0) * 1.08)
        case .ranges:
            let lowest = buckets.map(\.minimum).min() ?? 0
            let padding = max(2, (highest - lowest) * 0.1)
            return (lowest - padding)...(highest + padding)
        }
    }

    private func chart(barWidth: CGFloat) -> some View {
        Chart {
            if let selection {
                RuleMark(x: .value("Selecionado", selection.position))
                    .foregroundStyle(Palette.tertiaryText.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(buckets) { bucket in
                switch style {
                case .bars: bar(bucket, width: barWidth)
                case .ranges: rangeMarks(bucket, width: barWidth)
                }
            }
            if let goal {
                RuleMark(y: .value("Meta", goal.value))
                    .foregroundStyle(Palette.secondaryText)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartInspection { position in
            let bucket = position.flatMap { buckets.nearest(to: $0) }
            if bucket?.id != selection?.id { selection = bucket }
        }
        .chartXAxis { xAxis }
        .chartYAxis { yAxis }
    }

    private func isDimmed(_ bucket: SeriesBucket) -> Bool {
        selection != nil && selection?.id != bucket.id
    }

    private func bar(_ bucket: SeriesBucket, width: CGFloat) -> some ChartContent {
        BarMark(
            x: .value("Período", bucket.position), yStart: .value(name, 0.0),
            yEnd: .value(name, bucket.average), width: .fixed(width)
        )
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
        .foregroundStyle(color.opacity(isDimmed(bucket) ? 0.35 : 1))
        .accessibilityLabel(DateText.range(bucket.range))
        .accessibilityValue(format(bucket.average))
    }

    @ChartContentBuilder
    private func rangeMarks(_ bucket: SeriesBucket, width: CGFloat) -> some ChartContent {
        BarMark(
            x: .value("Período", bucket.position), yStart: .value("Mínima", bucket.minimum),
            yEnd: .value("Máxima", bucket.maximum), width: .fixed(min(width, 12))
        )
        .clipShape(.capsule)
        .foregroundStyle(color.opacity(isDimmed(bucket) ? 0.14 : 0.32))
        .accessibilityLabel(DateText.range(bucket.range))
        .accessibilityValue(
            "média \(format(bucket.average)), de \(format(bucket.minimum)) a \(format(bucket.maximum))")
        PointMark(x: .value("Período", bucket.position), y: .value("Média", bucket.average))
            .symbolSize(min(width, 9) * min(width, 9))
            .foregroundStyle(color.opacity(isDimmed(bucket) ? 0.45 : 1))
            .accessibilityHidden(true)
    }

    private var xAxis: some AxisContent {
        let ticks = AxisTick.ticks(for: range, size: size)
        return AxisMarks(values: ticks.map(\.position)) { value in
            AxisValueLabel(anchor: labelAnchor(at: value.index, of: ticks.count)) {
                if let position = value.as(Double.self),
                    let tick = ticks.first(where: { $0.position == position })
                {
                    Text(tick.label).font(Typography.axis).foregroundStyle(Palette.secondaryText)
                }
            }
        }
    }

    /// O nome do mês é escrito a partir do dia 1º; o dia fica centrado na sua barra, menos o último,
    /// que sairia pela borda.
    private func labelAnchor(at index: Int, of count: Int) -> UnitPoint {
        guard size == .day else { return .topLeading }
        return range.count > 10 && index == count - 1 ? .topTrailing : .top
    }

    private var yAxis: some AxisContent {
        AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Palette.hairline)
            AxisValueLabel {
                if let number = value.as(Double.self) {
                    Text((axisFormat ?? format)(number))
                        .font(Typography.axis)
                        .foregroundStyle(Palette.secondaryText)
                        .frame(width: Self.axisWidth - 6, alignment: .leading)
                }
            }
        }
    }
}

/// Curva das medições de um único dia.
struct DayCurveChart: View {
    let metric: MetricKind
    let samples: [MetricSample]
    @Binding var selection: MetricSample?

    private struct Segment: Identifiable {
        let id: Int
        let samples: [MetricSample]
    }

    /// A linha se interrompe onde a pulseira não mediu.
    private var segments: [Segment] {
        let gap = metric == .heartRate ? 45 : 130
        return DayTimeline.split(samples, gap: gap) { $0.minuteOfDay }.enumerated().map {
            Segment(id: $0.offset, samples: $0.element)
        }
    }

    private var yDomain: ClosedRange<Double> {
        let low = samples.map { $0.minimum ?? $0.value }.min() ?? 0
        let high = samples.map { $0.maximum ?? $0.value }.max() ?? 1
        switch metric {
        case .oxygenSaturation: return min(low - 1, 90)...100
        case .stress: return 0...100
        case .heartRate, .heartRateVariability:
            let padding = max(4, (high - low) * 0.12)
            return max(0, low - padding)...(high + padding)
        }
    }

    var body: some View {
        Chart {
            if let selection {
                RuleMark(x: .value("Selecionado", position(of: selection)))
                    .foregroundStyle(Palette.tertiaryText.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            switch metric {
            case .heartRate, .heartRateVariability: lines
            case .oxygenSaturation: hourlyRanges
            case .stress: halfHourBars
            }
        }
        .chartXScale(domain: 0.0...1_440.0)
        .chartYScale(domain: yDomain)
        .chartInspection { target in
            let sample = target.flatMap { target in
                samples.min { abs(position(of: $0) - target) < abs(position(of: $1) - target) }
            }
            if sample?.start != selection?.start { selection = sample }
        }
        .chartXAxis {
            AxisMarks(values: [0.0, 360, 720, 1_080, 1_440]) { value in
                AxisValueLabel(anchor: value.index == 0 ? .topLeading : value.index == 4 ? .topTrailing : .top) {
                    Text("\(value.index * 6)h").font(Typography.axis).foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Palette.hairline)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(metric.text(number)).font(Typography.axis).foregroundStyle(Palette.secondaryText)
                            .frame(width: 30, alignment: .leading)
                    }
                }
            }
        }
        .frame(height: 190)
        .inspectionFeedback(selection?.start)
        .chartTextSize()
    }

    /// Centro do intervalo medido, em minutos do dia.
    private func position(of sample: MetricSample) -> Double {
        metric == .heartRate ? Double(sample.minuteOfDay) : Double(sample.minuteOfDay) + sample.duration / 120
    }

    private func time(_ sample: MetricSample) -> String { DateText.clock(sample.minuteOfDay) }

    private var lines: some ChartContent {
        ForEach(segments) { segment in
            ForEach(segment.samples, id: \.start) { sample in
                LineMark(
                    x: .value("Horário", position(of: sample)), y: .value(metric.style.title, sample.value),
                    series: .value("Trecho", segment.id)
                )
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .foregroundStyle(metric.style.color)
                .accessibilityLabel(time(sample))
                .accessibilityValue(metric.textWithUnit(sample.value))
                if metric == .heartRateVariability || segment.samples.count == 1 {
                    PointMark(
                        x: .value("Horário", position(of: sample)), y: .value(metric.style.title, sample.value)
                    )
                    .symbolSize(40)
                    .foregroundStyle(metric.style.color)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private var hourlyRanges: some ChartContent {
        ForEach(samples, id: \.start) { sample in
            BarMark(
                x: .value("Horário", position(of: sample)),
                yStart: .value("Mínima", (sample.minimum ?? sample.value) - 0.2),
                yEnd: .value("Máxima", (sample.maximum ?? sample.value) + 0.2), width: .fixed(7)
            )
            .clipShape(.capsule)
            .foregroundStyle(metric.style.color)
            .accessibilityLabel(time(sample))
            .accessibilityValue(
                "de \(metric.text(sample.minimum ?? sample.value)) a \(metric.text(sample.maximum ?? sample.value))%")
        }
    }

    private var halfHourBars: some ChartContent {
        ForEach(samples, id: \.start) { sample in
            BarMark(
                x: .value("Horário", position(of: sample)), yStart: .value("Estresse", 0.0),
                yEnd: .value("Estresse", sample.value), width: .fixed(4)
            )
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
            .foregroundStyle(metric.style.color)
            .accessibilityLabel(time(sample))
            .accessibilityValue(metric.text(sample.value))
        }
    }
}

/// Passos por hora de um dia.
struct HourlyStepsChart: View {
    let hourly: [Int]
    @Binding var selection: Int?

    private struct Hour: Identifiable {
        let id: Int
        let steps: Int
    }

    private var hours: [Hour] { hourly.enumerated().map { Hour(id: $0.offset, steps: $0.element) } }

    var body: some View {
        Chart {
            ForEach(hours) { hour in
                BarMark(
                    x: .value("Hora", Double(hour.id) + 0.5), yStart: .value("Passos", 0.0),
                    yEnd: .value("Passos", Double(hour.steps)), width: .fixed(8)
                )
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
                .foregroundStyle(Palette.activity.opacity(selection == nil || selection == hour.id ? 1 : 0.35))
                .accessibilityLabel("\(hour.id)h")
                .accessibilityValue("\(hour.steps) passos")
            }
        }
        .chartXScale(domain: 0.0...24.0)
        .chartYScale(domain: 0.0...Double(max(500, hourly.max() ?? 0)))
        .chartInspection { position in
            let hour = position.map { min(23, max(0, Int($0))) }
            if hour != selection { selection = hour }
        }
        .chartXAxis {
            AxisMarks(values: [0.0, 6, 12, 18, 24]) { value in
                AxisValueLabel(anchor: value.index == 0 ? .topLeading : value.index == 4 ? .topTrailing : .top) {
                    Text("\(value.index * 6)h").font(Typography.axis).foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Palette.hairline)
                AxisValueLabel {
                    if let steps = value.as(Double.self) {
                        Text(NumberText.grouped(Int(steps))).font(Typography.axis)
                            .foregroundStyle(Palette.secondaryText)
                            .frame(width: 36, alignment: .leading)
                    }
                }
            }
        }
        .frame(height: 150)
        .inspectionFeedback(selection)
        .chartTextSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Passos por hora")
        .accessibilityIdentifier("passos-por-hora")
    }
}

/// Horários de dormir e acordar das últimas noites: cada barra vai de um ao outro.
struct SleepScheduleChart: View {
    let nights: [SleepSession]
    let range: DayRange
    let regularity: SleepRegularity?
    /// Noite em destaque.
    let highlighted: LocalDay

    /// O eixo cresce para baixo, como um dia: por isso os minutos entram com o sinal trocado.
    private var yDomain: ClosedRange<Double> {
        let first = Double(nights.map(\.startMinute).min() ?? -60)
        let last = Double(nights.map(\.endMinute).max() ?? 480)
        return (-last - 40)...(-first + 40)
    }

    /// Horas cheias, de três em três.
    private var hourMarks: [Double] {
        let first = Int((-yDomain.upperBound / 180).rounded(.up)) * 180
        let last = Int(-yDomain.lowerBound)
        return stride(from: first, through: last, by: 180).map { -Double($0) }
    }

    var body: some View {
        Chart {
            ForEach(nights) { night in
                BarMark(
                    x: .value("Noite", Double(night.day.daysSinceEpoch)),
                    yStart: .value("Dormiu", -Double(night.startMinute)),
                    yEnd: .value("Acordou", -Double(night.endMinute)), width: .fixed(10)
                )
                .clipShape(.capsule)
                .foregroundStyle(Palette.sleep.opacity(night.day == highlighted ? 1 : 0.5))
                .accessibilityLabel(DateText.range(DayRange(first: night.day, last: night.day)))
                .accessibilityValue(
                    "das \(DateText.clock(night.startMinute)) às \(DateText.clock(night.endMinute))")
            }
            if let regularity {
                average(regularity.averageStartMinute, "média \(clock(regularity.averageStartMinute))", .top)
                average(regularity.averageEndMinute, "média \(clock(regularity.averageEndMinute))", .bottom)
            }
        }
        .chartXScale(
            domain: (Double(range.first.daysSinceEpoch) - 0.6)...(Double(range.last.daysSinceEpoch) + 0.6)
        )
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: range.days.map { Double($0.daysSinceEpoch) }) { value in
                AxisValueLabel(anchor: .top) {
                    if let position = value.as(Double.self) {
                        Text(DateText.weekdayInitial(LocalDay(daysSinceEpoch: Int(position))))
                            .font(Typography.axis).foregroundStyle(Palette.secondaryText)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: hourMarks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Palette.hairline)
                AxisValueLabel {
                    if let minute = value.as(Double.self) {
                        Text(DateText.clock(-Int(minute))).font(Typography.axis)
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
            }
        }
        .frame(height: 200)
        .chartTextSize()
    }

    private func clock(_ minute: Double) -> String { DateText.clock(Int(minute.rounded())) }

    private func average(
        _ minute: Double, _ label: String, _ position: AnnotationPosition
    ) -> some ChartContent {
        RuleMark(y: .value("Média", -minute))
            .foregroundStyle(Palette.secondaryText)
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .annotation(position: position, alignment: .leading, spacing: 2) {
                Text(label).font(.caption2).foregroundStyle(Palette.secondaryText)
            }
    }
}
