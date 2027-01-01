import BandAnalytics
import BandCore
import BandDashboard
import BandSync
import SwiftUI

struct HealthView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source

    @State private var period: HistoryPeriod = .today
    @State private var histories: [MetricKind: MetricHistory] = [:]
    @State private var loadedPeriod: HistoryPeriod?
    @State private var hasFailed = false
    @State private var attempt = 0
    @State private var showsLiveMeasurement = false
    /// Liga cada cartão à tela que cresce a partir dele.
    @Namespace private var cards

    private static let order: [MetricKind] = [.heartRate, .heartRateVariability, .oxygenSaturation, .stress]

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let period: HistoryPeriod
        let attempt: Int
    }

    var body: some View {
        NavigationStack {
            Page {
                SegmentPicker(
                    title: "Período", options: HistoryPeriod.allCases, selection: $period, label: \.title)
                if hasFailed {
                    LoadFailure { attempt += 1 }
                } else if loadedPeriod == nil {
                    SkeletonCards(56, 56, 56, 56)
                } else {
                    ForEach(Self.order, id: \.self) { metric in
                        if let history = histories[metric] {
                            NavigationLink(value: metric) {
                                MetricHistoryCard(history: history)
                                    .zoomSource(metric, in: cards)
                            }
                            .buttonStyle(.cardPress)
                            .accessibilityIdentifier("cartao-\(metric.rawValue)")
                        }
                    }
                    .opacity(loadedPeriod == period ? 1 : 0.5)
                }
                liveButton
            }
            .refreshable { await source.provider.refresh() }
            .navigationTitle("Saúde")
            .navigationDestination(for: MetricKind.self) { metric in
                MetricDetailView(metric: metric, initialPeriod: period).zoomDestination(metric, in: cards)
            }
            .sheet(isPresented: $showsLiveMeasurement) { LiveHeartRateView() }
        }
        .task(
            id: LoadKey(
                day: model.today, revision: source.provider.dataRevision, period: period, attempt: attempt)
        ) { await load() }
    }

    private var liveButton: some View {
        Button {
            showsLiveMeasurement = true
        } label: {
            Label("Medir frequência cardíaca agora", systemImage: "heart.circle")
        }
        .buttonStyle(.secondaryAction)
        .accessibilityIdentifier("medir-agora")
        .reveal()
    }

    private func load() async {
        let start = ContinuousClock.now
        do {
            var loaded: [MetricKind: MetricHistory] = [:]
            for metric in Self.order {
                loaded[metric] = try await source.builder.metric(metric, period: period, endingAt: model.today)
            }
            if loadedPeriod == nil { await Motion.finishWait(since: start) }
            guard !Task.isCancelled else { return }
            withAnimation(Motion.standard) {
                histories = loaded
                loadedPeriod = period
                hasFailed = false
            }
        } catch {
            if !Task.isCancelled { hasFailed = histories.isEmpty }
        }
    }
}

/// Resumo de uma grandeza no período escolhido.
private struct MetricHistoryCard: View {
    let history: MetricHistory

    private var metric: MetricKind { history.metric }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                CardHeader(style: metric.style, showsDisclosure: true)
                if history.isEmpty {
                    Text(history.period == .today ? "Sem registro hoje" : "Sem registros neste período")
                        .font(.subheadline)
                        .foregroundStyle(Palette.tertiaryText)
                } else {
                    HStack(alignment: .bottom, spacing: Spacing.regular) {
                        numbers
                        Spacer(minLength: 0)
                        chart
                            .frame(maxWidth: 150)
                            .frame(height: 56)
                    }
                    ComparisonText(comparison: history.comparison, unavailable: "Sem dados suficientes para comparar") {
                        MetricText.comparison($0, metric: metric, period: history.period)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var numbers: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Média")
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
            Figure(value: history.average.map(metric.text) ?? "–", unit: metric.unit)
            Text(MetricText.range(history))
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    @ViewBuilder private var chart: some View {
        if history.period == .today {
            switch metric {
            case .heartRate: Sparkline(day: history.samples, color: metric.style.color, minimumSpan: 40)
            case .heartRateVariability: Sparkline(day: history.samples, color: metric.style.color, minimumSpan: 30)
            case .oxygenSaturation: MiniBars.oxygen(history.samples)
            case .stress: MiniBars.stress(history.samples)
            }
        } else {
            MiniRanges(history: history)
        }
    }
}

/// Mínima, média e máxima de cada período, em miniatura. Cada faixa se abre a partir da média.
private struct MiniRanges: View {
    let history: MetricHistory

    private var ranges: [RangeMarks.Range] {
        let low = history.minimum ?? 0
        let span = max(1, (history.maximum ?? 1) - low)
        let fullRange = history.range.extended(to: history.bucketSize)
        let first = Double(fullRange.first.daysSinceEpoch) - 0.5
        return history.buckets.map { bucket in
            RangeMarks.Range(
                position: (bucket.position - first) / Double(fullRange.count), low: (bucket.minimum - low) / span,
                average: (bucket.average - low) / span, high: (bucket.maximum - low) / span)
        }
    }

    /// Espaço de um período, em fração da largura.
    private var slot: Double {
        let days = history.range.extended(to: history.bucketSize).count
        return Double(history.buckets.first?.slot.count ?? 1) / Double(max(1, days))
    }

    var body: some View {
        let ranges = ranges
        let color = history.metric.style.color
        Drawing(id: history.range, animation: Motion.queue) { progress in
            ZStack {
                RangeMarks(ranges: ranges, slot: slot, progress: progress).fill(color.opacity(0.32))
                RangeMarks(ranges: ranges, slot: slot, progress: progress, showsAverage: true).fill(color)
            }
        }
        .accessibilityHidden(true)
    }
}

/// As faixas ou, com `showsAverage`, os pontos das médias. Tudo em frações da área, com y crescendo para cima.
private nonisolated struct RangeMarks: Shape {
    nonisolated struct Range: Sendable {
        let position: Double
        let low: Double
        let average: Double
        let high: Double
    }

    let ranges: [Range]
    let slot: Double
    var progress: Double
    var showsAverage = false

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let width = min(8, max(2, rect.width * CGFloat(slot) * 0.6))
        var path = Path()
        for (index, range) in ranges.enumerated() {
            let growth = CGFloat(Motion.cascade(progress, item: index, of: ranges.count))
            guard growth > 0 else { continue }
            let x = rect.minX + CGFloat(range.position) * rect.width
            let middle = y(range.average, in: rect)
            if showsAverage {
                let dot = max(3, width * 0.8) * growth
                path.addEllipse(in: CGRect(x: x - dot / 2, y: middle - dot / 2, width: dot, height: dot))
            } else {
                // A menor faixa visível é um ponto, que não pode sair pela base.
                let full = max(width, y(range.low, in: rect) - y(range.high, in: rect))
                let top = min(y(range.high, in: rect), rect.maxY - full)
                let high = middle + (top - middle) * growth
                let low = middle + (top + full - middle) * growth
                let column = CGRect(x: x - width / 2, y: high, width: width, height: max(0, low - high))
                let corner = min(width, column.height) / 2
                path.addRoundedRect(in: column, cornerSize: CGSize(width: corner, height: corner))
            }
        }
        return path
    }

    private func y(_ fraction: Double, in rect: CGRect) -> CGFloat {
        rect.maxY - rect.height * CGFloat(fraction)
    }
}

/// Frases sobre uma grandeza, iguais no cartão e no detalhe.
enum MetricText {
    static func range(_ history: MetricHistory) -> String {
        guard let minimum = history.minimum, let maximum = history.maximum else { return "" }
        return "Mín. \(history.metric.text(minimum)) · Máx. \(history.metric.text(maximum))"
    }

    static func comparison(_ comparison: PeriodComparison, metric: MetricKind, period: HistoryPeriod) -> String {
        let previous = "\(metric.textWithUnit(comparison.previous)) \(period.inPreviousTitle)"
        return switch comparison.direction {
        case .stable: "Estável: era \(previous)"
        case .up: "Subiu: era \(previous)"
        case .down: "Caiu: era \(previous)"
        }
    }
}
