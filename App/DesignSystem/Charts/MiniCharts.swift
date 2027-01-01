import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Minigráfico de linha dos cartões, sem eixos: mostra a forma, não os valores. A linha se traça quando o
/// cartão entra na tela.
struct Sparkline: View {
    /// Trechos contínuos em coordenadas de 0 a 1 (y cresce para cima).
    private let segments: [[CGPoint]]
    private let color: Color

    /// Curva de um dia, em médias de 20 minutos.
    init(day samples: [MetricSample], color: Color, minimumSpan: Double) {
        let averaged = Dictionary(grouping: samples) { $0.minuteOfDay / 20 }
            .sorted { $0.key < $1.key }
            .map { slot, items -> (minute: Int, value: Double) in
                let total = items.reduce(0.0) { $0 + $1.value }
                return (minute: slot * 20, value: total / Double(items.count))
            }
        let scale = Self.scale(averaged.map(\.value), minimumSpan: minimumSpan)
        segments = DayTimeline.split(averaged, gap: 60) { $0.minute }.map { segment in
            segment.map { point in CGPoint(x: Double(point.minute) / 1_440, y: scale(point.value)) }
        }
        self.color = color
    }

    /// Um ponto por dia. Dias sem dado interrompem a linha.
    init(week points: [DayPoint], endingAt last: LocalDay, color: Color, minimumSpan: Double) {
        let range = DayRange(endingAt: last, count: 7)
        let scale = Self.scale(points.map(\.average), minimumSpan: minimumSpan)
        segments = DayTimeline.split(points.filter { range.contains($0.day) }, gap: 1) {
            $0.day.daysSinceEpoch
        }.map { segment in
            segment.map { point in
                CGPoint(x: Double(range.first.days(until: point.day)) / 6, y: scale(point.average))
            }
        }
        self.color = color
    }

    /// Uma variação pequena continua parecendo pequena: a escala nunca é menor que `minimumSpan`.
    private static func scale(_ values: [Double], minimumSpan: Double) -> (Double) -> Double {
        guard let low = values.min(), let high = values.max() else { return { _ in 0.5 } }
        let span = max(high - low, minimumSpan)
        let base = (low + high) / 2 - span / 2
        return { ($0 - base) / span }
    }

    var body: some View {
        Drawing { progress in
            TracedLine(segments: segments, color: color, progress: progress)
        }
        .accessibilityHidden(true)
    }
}

/// Barras de mínima a máxima por hora (SpO₂) ou de zero ao valor (estresse). Crescem uma depois da outra.
struct MiniBars: View {
    nonisolated struct Bar: Sendable {
        /// De 0 a 1 na horizontal.
        let position: Double
        let low: Double
        let high: Double
    }

    let bars: [Bar]
    let domain: ClosedRange<Double>
    let width: CGFloat
    let color: Color

    static func oxygen(_ samples: [MetricSample]) -> MiniBars {
        MiniBars(
            bars: samples.map {
                Bar(
                    position: (Double($0.minuteOfDay) + 30) / 1_440, low: $0.minimum ?? $0.value,
                    high: $0.maximum ?? $0.value)
            }, domain: 88...100, width: 4, color: Palette.oxygen)
    }

    static func stress(_ samples: [MetricSample]) -> MiniBars {
        let hours = Dictionary(grouping: samples) { $0.minuteOfDay / 60 }
        return MiniBars(
            bars: hours.map { hour, items -> Bar in
                let total = items.reduce(0.0) { $0 + $1.value }
                return Bar(position: (Double(hour) + 0.5) / 24, low: 0, high: total / Double(items.count))
            }.sorted { $0.position < $1.position }, domain: 0...100, width: 4, color: Palette.stress)
    }

    var body: some View {
        Drawing(animation: Motion.queue) { progress in
            GrowingBars(bars: bars, domain: domain, width: width, progress: progress).fill(color)
        }
        .accessibilityHidden(true)
    }
}

private nonisolated struct GrowingBars: Shape {
    let bars: [MiniBars.Bar]
    let domain: ClosedRange<Double>
    let width: CGFloat
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, bar) in bars.enumerated() {
            let growth = CGFloat(Motion.cascade(progress, item: index, of: bars.count))
            guard growth > 0 else { continue }
            let top = y(bar.high, in: rect)
            let full = max(width, y(bar.low, in: rect) - top)
            // A barra cresce a partir da sua base, que pode não ser o zero.
            let base = min(top, rect.maxY - full) + full
            let height = full * growth
            let column = CGRect(
                x: rect.minX + CGFloat(bar.position) * rect.width - width / 2, y: base - height, width: width,
                height: height)
            path.addRoundedRect(in: column, cornerSize: CGSize(width: width / 2, height: min(width, height) / 2))
        }
        return path
    }

    private func y(_ value: Double, in rect: CGRect) -> CGFloat {
        let clamped = min(domain.upperBound, max(domain.lowerBound, value))
        let fraction = (clamped - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
        return rect.minY + rect.height * CGFloat(1 - fraction)
    }
}

/// Progresso até a meta. O trilho é um tom mais fraco da mesma cor.
struct GoalRing: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 8

    private var turn: CGFloat { CGFloat(min(1, max(0, fraction))) }

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: lineWidth)
            Drawing { progress in
                Circle()
                    .trim(from: 0, to: turn * CGFloat(progress))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    // Sem passos, a ponta redonda deixaria um ponto no alto do anel.
                    .opacity(turn > 0 && progress > 0 ? 1 : 0)
            }
            .animation(Motion.grow, value: fraction)
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// Quanto já foi reunido de um total. Não é uma espera: enche uma vez e para.
struct LevelBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.raised)
                Drawing(animation: Motion.grow) { progress in
                    Capsule()
                        .fill(color)
                        .frame(width: max(0, proxy.size.width * CGFloat(min(1, max(0, fraction)) * progress)))
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// Um sinal contra a faixa habitual da própria pessoa. O marcador parte do centro da faixa e corre até o valor.
struct BaselineGauge: View {
    let standing: SignalStanding
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let range = standing.baseline.typicalRange
            let low = position(range.lowerBound, in: proxy.size.width)
            let high = position(range.upperBound, in: proxy.size.width)
            let value = position(standing.value, in: proxy.size.width)
            let middle = (low + high) / 2
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.raised).frame(height: 6)
                Drawing(animation: Motion.grow) { progress in
                    let band = (high - low) * CGFloat(progress)
                    let marker = middle + (value - middle) * CGFloat(progress)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(color.opacity(0.4))
                            .frame(width: max(0, band), height: 6)
                            .offset(x: middle - band / 2)
                        Circle()
                            .fill(color)
                            .frame(width: 10, height: 10)
                            .padding(2)
                            .background(Palette.surface, in: .circle)
                            .offset(x: marker - 7)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }

    /// Metade da largura mostra a faixa habitual; valores extremos encostam na borda.
    private func position(_ value: Double, in width: CGFloat) -> CGFloat {
        let range = standing.baseline.typicalRange
        let reach = (range.upperBound - range.lowerBound) * 1.2
        let fraction = (value - standing.baseline.center + reach) / (reach * 2)
        return 7 + (width - 14) * CGFloat(min(1, max(0, fraction)))
    }
}

/// Barra fina com a divisão da noite entre os estágios. Os números ficam na lista ao lado dela.
struct StageBar: View {
    let session: SleepSession

    private typealias Part = (stage: SleepStage, minutes: Int)

    private var parts: [Part] {
        SleepStage.displayOrder.map { ($0, session.minutes(in: $0)) }.filter { $0.minutes > 0 }
    }

    private func width(of part: Part, in total: CGFloat) -> CGFloat {
        let minutes = parts.reduce(0) { $0 + $1.minutes }
        let available = total - CGFloat(parts.count - 1) * 2
        return max(2, available * CGFloat(part.minutes) / CGFloat(max(1, minutes)))
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 2) {
                ForEach(parts, id: \.stage) { part in
                    part.stage.color.frame(width: width(of: part, in: proxy.size.width))
                }
            }
            .clipShape(.capsule)
        }
        .frame(height: 8)
        .drawnFromLeading(id: session.id)
        .accessibilityHidden(true)
    }
}

extension SleepStage {
    /// Do mais profundo ao acordado, como nas listas.
    static let displayOrder: [SleepStage] = [.deep, .rem, .light, .awake]
}

/// Explica a linha tracejada de um gráfico. Fica abaixo dele: dentro, o texto cairia sobre as barras.
struct DashedLineLegend: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 6) {
            LegendKey(shape: .dashes, color: Palette.secondaryText)
            Text(text).font(.caption).foregroundStyle(Palette.secondaryText)
        }
    }
}

/// Marca de legenda no formato do que ela representa.
struct LegendKey: View {
    enum Shape { case line, dashes, bar, arc, dot }
    let shape: Shape
    let color: Color

    var body: some View {
        Group {
            switch shape {
            case .line: Capsule().fill(color).frame(width: 14, height: 2.5)
            case .dashes:
                HStack(spacing: 3) {
                    ForEach(0..<2, id: \.self) { _ in Rectangle().fill(color).frame(width: 6, height: 1.5) }
                }
            case .bar: Capsule().fill(color).frame(width: 5, height: 13)
            case .arc: Capsule().fill(color).frame(width: 14, height: 7)
            case .dot: Circle().fill(color).frame(width: 9, height: 9)
            }
        }
        .frame(width: 16, height: 14)
        .accessibilityHidden(true)
    }
}
