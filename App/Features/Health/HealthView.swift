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
                    title: "Período", options: HistoryPeriod.allCases, selection: $period, label: \.shortTitle)
                if hasFailed {
                    LoadFailure { attempt += 1 }
                } else {
                    ForEach(Self.order, id: \.self) { metric in
                        if let history = histories[metric] {
                            NavigationLink(value: metric) {
                                MetricHistoryCard(history: history)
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
            .navigationDestination(for: MetricKind.self) {
                MetricDetailView(metric: $0, initialPeriod: period)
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
    }

    private func load() async {
        do {
            var loaded: [MetricKind: MetricHistory] = [:]
            for metric in Self.order {
                loaded[metric] = try await source.builder.metric(metric, period: period, endingAt: model.today)
            }
            guard !Task.isCancelled else { return }
            withAnimation(Motion.gentle) {
                histories = loaded
                loadedPeriod = period
                hasFailed = false
            }
        } catch {
            if !Task.isCancelled { hasFailed = histories.isEmpty }
        }
    }
}

extension HistoryPeriod {
    /// Cinco opções precisam caber na largura do iPhone.
    var shortTitle: String {
        switch self {
        case .today: "Hoje"
        case .week: "7 dias"
        case .month: "30 dias"
        case .quarter: "90 dias"
        case .year: "1 ano"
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

/// Mínima, média e máxima de cada período, em miniatura.
private struct MiniRanges: View {
    let history: MetricHistory

    var body: some View {
        Canvas { context, size in
            let low = history.minimum ?? 0
            let span = max(1, (history.maximum ?? 1) - low)
            let first = Double(history.range.first.daysSinceEpoch) - 0.5
            let slot = size.width / CGFloat(history.range.count)
            let days = CGFloat(history.buckets.map(\.dayCount).max() ?? 1)
            let width = min(8, max(2, slot * days * 0.6))
            func y(_ value: Double) -> CGFloat { size.height * CGFloat(1 - (value - low) / span) }
            for bucket in history.buckets {
                let x = CGFloat((bucket.position - first) / Double(history.range.count)) * size.width
                let top = y(bucket.maximum)
                let height = max(width, y(bucket.minimum) - top)
                let rect = CGRect(x: x - width / 2, y: min(top, size.height - height), width: width, height: height)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: width / 2),
                    with: .color(history.metric.style.color.opacity(0.32)))
                let middle = y(bucket.average)
                let dot = max(3, width * 0.8)
                context.fill(
                    Path(ellipseIn: CGRect(x: x - dot / 2, y: middle - dot / 2, width: dot, height: dot)),
                    with: .color(history.metric.style.color))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Frases sobre uma grandeza, iguais no cartão e no detalhe.
enum MetricText {
    static func range(_ history: MetricHistory) -> String {
        guard let minimum = history.minimum, let maximum = history.maximum else { return "" }
        return "Mín. \(history.metric.text(minimum)) · Máx. \(history.metric.text(maximum))"
    }

    static func comparison(_ comparison: PeriodComparison, metric: MetricKind, period: HistoryPeriod) -> String {
        let reference = period == .today ? "ontem" : "nos \(period.previousTitle)"
        let previous = "\(metric.text(comparison.previous)) \(metric.unit)"
        return switch comparison.direction {
        case .stable: "Estável: era \(previous) \(reference)"
        case .up: "Subiu: era \(previous) \(reference)"
        case .down: "Caiu: era \(previous) \(reference)"
        }
    }
}
