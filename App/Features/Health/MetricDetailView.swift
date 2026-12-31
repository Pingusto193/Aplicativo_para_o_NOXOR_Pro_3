import BandAnalytics
import BandCore
import BandDashboard
import BandSync
import SwiftUI

/// Detalhe de uma grandeza: gráfico interativo, resumo, comparação e a ficha da medição.
struct MetricDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source

    let metric: MetricKind
    @State private var period: HistoryPeriod
    @State private var history: MetricHistory?
    @State private var selectedBucket: SeriesBucket?
    @State private var selectedSample: MetricSample?

    init(metric: MetricKind, initialPeriod: HistoryPeriod = .today) {
        self.metric = metric
        _period = State(initialValue: initialPeriod)
    }

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let period: HistoryPeriod
    }

    var body: some View {
        Page {
            SegmentPicker(
                title: "Período", options: HistoryPeriod.allCases, selection: $period, label: \.shortTitle)
            if let history {
                chartCard(history)
                if !history.isEmpty { summaryCard(history) }
                if metric == .heartRate { restingCard(history) }
            } else {
                Color.clear.frame(height: 320)
            }
            if let descriptor = MetricCatalog.descriptor(metric.descriptorID) {
                AboutMetricCard(descriptor: descriptor)
            }
        }
        .navigationTitle(metric.style.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: LoadKey(day: model.today, revision: source.provider.dataRevision, period: period)) {
            let loaded = try? await source.builder.metric(metric, period: period, endingAt: model.today)
            guard !Task.isCancelled else { return }
            selectedBucket = nil
            selectedSample = nil
            withAnimation(Motion.gentle) { history = loaded }
        }
    }

    // MARK: Gráfico

    private func chartCard(_ history: MetricHistory) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                if history.isEmpty {
                    CardHeader(style: metric.style)
                    Text(
                        history.period == .today
                            ? "A pulseira ainda não registrou esta medição hoje."
                            : "Nenhum registro neste período."
                    )
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                } else {
                    readout(history)
                    if history.period == .today {
                        DayCurveChart(metric: metric, samples: valid(history.samples), selection: $selectedSample)
                    } else {
                        HistoryChart(
                            buckets: history.buckets, range: history.range, size: history.bucketSize,
                            style: .ranges, color: metric.style.color, name: metric.style.title,
                            format: { metric.text($0) }, selection: $selectedBucket)
                    }
                    if let legend = legend(history) {
                        Text(legend).font(.caption).foregroundStyle(Palette.tertiaryText)
                    }
                    ShowValuesButton(table: table(history))
                }
            }
        }
    }

    private func valid(_ samples: [MetricSample]) -> [MetricSample] {
        samples.filter { $0.quality == .plausible }
    }

    @ViewBuilder private func readout(_ history: MetricHistory) -> some View {
        if let sample = selectedSample {
            ChartReadout(
                label: "\(DateText.clock(sample.minuteOfDay))", value: sampleValue(sample), unit: metric.unit)
        } else if let bucket = selectedBucket {
            ChartReadout(
                label: DateText.range(bucket.range), value: metric.text(bucket.average), unit: metric.unit,
                detail: "de \(metric.text(bucket.minimum)) a \(metric.text(bucket.maximum))")
        } else {
            ChartReadout(
                label: history.period == .today ? "Média de hoje" : "Média em \(history.period.title)",
                value: history.average.map(metric.text) ?? "–", unit: metric.unit,
                detail: MetricText.range(history))
        }
    }

    private func sampleValue(_ sample: MetricSample) -> String {
        if let minimum = sample.minimum, let maximum = sample.maximum, minimum != maximum {
            return "\(metric.text(minimum)) a \(metric.text(maximum))"
        }
        return metric.text(sample.value)
    }

    private func legend(_ history: MetricHistory) -> String? {
        if history.period != .today { return "Barra: da mínima à máxima. Ponto: média." }
        return metric == .oxygenSaturation ? "Barra: da mínima à máxima de cada hora." : nil
    }

    private func table(_ history: MetricHistory) -> ValueTable {
        var rows: [ValueTable.Row] = []
        if history.period == .today {
            for sample in valid(history.samples).reversed() {
                rows.append(
                    ValueTable.Row(
                        label: DateText.clock(sample.minuteOfDay), value: "\(sampleValue(sample)) \(metric.unit)"))
            }
        } else {
            for bucket in history.buckets.reversed() {
                rows.append(
                    ValueTable.Row(
                        label: DateText.range(bucket.range), value: "\(metric.text(bucket.average)) \(metric.unit)",
                        detail: "\(metric.text(bucket.minimum)) a \(metric.text(bucket.maximum))"))
            }
        }
        return ValueTable(title: metric.style.title, subtitle: history.period.title, rows: rows)
    }

    // MARK: Resumo

    private func summaryCard(_ history: MetricHistory) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                HStack(alignment: .top) {
                    Fact(label: "Mínima", value: history.minimum.map(metric.text) ?? "–", unit: metric.unit)
                    Fact(label: "Máxima", value: history.maximum.map(metric.text) ?? "–", unit: metric.unit)
                    Fact(
                        label: history.period == .today ? "Medições" : "Dias com dados",
                        value: history.period == .today ? "\(history.measurementCount)" : "\(history.daysWithData)")
                }
                Divided()
                ComparisonText(
                    comparison: history.comparison, unavailable: "Sem dados suficientes para comparar"
                ) { MetricText.comparison($0, metric: metric, period: history.period) }
            }
        }
    }

    private func restingCard(_ history: MetricHistory) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                ChartReadout(
                    label: history.period == .today ? "FC de repouso" : "FC de repouso, média",
                    value: history.restingAverage.map { MetricKind.heartRate.text($0) } ?? "–",
                    unit: history.restingAverage == nil ? nil : "bpm")
                if history.resting.count > 1 {
                    RestingTrend(buckets: history.resting, range: history.range)
                        .frame(height: 64)
                }
                if let comparison = history.restingComparison {
                    ComparisonText(comparison: comparison, unavailable: "") {
                        MetricText.comparison($0, metric: .heartRate, period: history.period)
                    }
                }
                Text(
                    history.restingAverage == nil
                        ? "Precisa de ao menos 6 medições durante o sono ou entre 0h e 6h."
                        : "Calculada pelo app: os 10% mais baixos dos batimentos durante o sono."
                )
                .font(.caption)
                .foregroundStyle(Palette.tertiaryText)
            }
        }
    }
}

/// Linha simples da FC de repouso no período.
private struct RestingTrend: View {
    let buckets: [SeriesBucket]
    let range: DayRange

    var body: some View {
        Canvas { context, size in
            let values = buckets.map(\.average)
            guard let low = values.min(), let high = values.max() else { return }
            let span = max(8, high - low)
            let base = (low + high) / 2 - span / 2
            let first = Double(range.first.daysSinceEpoch)
            let length = Double(max(1, range.count - 1))
            let points = buckets.map { bucket in
                CGPoint(
                    x: 5 + (size.width - 10) * CGFloat((bucket.position - first) / length),
                    y: 5 + (size.height - 10) * CGFloat(1 - (bucket.average - base) / span))
            }
            var line = Path()
            line.addLines(points)
            context.stroke(
                line, with: .color(Palette.heart),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let last = points.last {
                context.fill(
                    Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)),
                    with: .color(Palette.heart))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Ficha técnica resumida: de onde vem, o quanto confiar.
struct AboutMetricCard: View {
    let descriptor: MetricDescriptor

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Sobre esta medição").font(Typography.section)
                MetricFacts(descriptor: descriptor)
            }
        }
    }
}

struct MetricFacts: View {
    let descriptor: MetricDescriptor

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            fact("Origem", descriptor.origin.label)
            fact("Unidade", descriptor.unit)
            fact("Coleta", descriptor.collectionInterval)
            fact("Disponibilidade", descriptor.availability)
            fact("Leitura dos dados", descriptor.decoding)
            fact("Limitações", descriptor.limitations)
            fact("Situação", descriptor.stage.label)
        }
    }

    private func fact(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Palette.tertiaryText)
            Text(text).font(.subheadline).foregroundStyle(Palette.text)
        }
        .accessibilityElement(children: .combine)
    }
}
