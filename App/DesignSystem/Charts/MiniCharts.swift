import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Minigráfico de linha dos cartões, sem eixos: mostra a forma, não os valores.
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
        Canvas { context, size in
            let inset: CGFloat = 4
            let width = size.width - inset * 2
            let height = size.height - inset * 2
            func place(_ point: CGPoint) -> CGPoint {
                CGPoint(x: inset + point.x * width, y: inset + (1 - point.y) * height)
            }
            for segment in segments {
                var line = Path()
                line.addLines(segment.map(place))
                context.stroke(
                    line, with: .color(color),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let last = segments.last?.last.map(place) {
                context.fill(
                    Path(ellipseIn: CGRect(x: last.x - 6, y: last.y - 6, width: 12, height: 12)),
                    with: .color(Palette.surface))
                context.fill(
                    Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)),
                    with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Barras de mínima a máxima por hora (SpO₂) ou de zero ao valor (estresse).
struct MiniBars: View {
    struct Bar: Hashable {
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
            }, domain: 0...100, width: 4, color: Palette.stress)
    }

    var body: some View {
        Canvas { context, size in
            func y(_ value: Double) -> CGFloat {
                let clamped = min(domain.upperBound, max(domain.lowerBound, value))
                let fraction = (clamped - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                return size.height * CGFloat(1 - fraction)
            }
            for bar in bars {
                let top = y(bar.high)
                let height = max(width, y(bar.low) - top)
                let rect = CGRect(
                    x: CGFloat(bar.position) * size.width - width / 2, y: min(top, size.height - height),
                    width: width, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Progresso até a meta. O trilho é um tom mais fraco da mesma cor.
struct GoalRing: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 8

    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, shown))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .onChange(of: fraction, initial: true) { _, value in
            if reduceMotion { shown = value } else { withAnimation(.easeOut(duration: 0.8)) { shown = value } }
        }
        .accessibilityHidden(true)
    }
}

/// Um sinal contra a faixa habitual da própria pessoa.
struct BaselineGauge: View {
    let standing: SignalStanding
    let color: Color

    var body: some View {
        Canvas { context, size in
            let range = standing.baseline.typicalRange
            let half = (range.upperBound - range.lowerBound) / 2
            // Metade da largura mostra a faixa habitual; valores extremos encostam na borda.
            let domain = (standing.baseline.center - half * 2.4)...(standing.baseline.center + half * 2.4)
            func x(_ value: Double) -> CGFloat {
                let clamped = min(domain.upperBound, max(domain.lowerBound, value))
                let fraction = (clamped - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                return 7 + (size.width - 14) * CGFloat(fraction)
            }
            let middle = size.height / 2
            context.fill(
                Path(roundedRect: CGRect(x: 0, y: middle - 3, width: size.width, height: 6), cornerRadius: 3),
                with: .color(Palette.raised))
            let band = CGRect(
                x: x(range.lowerBound), y: middle - 3, width: x(range.upperBound) - x(range.lowerBound), height: 6)
            context.fill(Path(roundedRect: band, cornerRadius: 3), with: .color(color.opacity(0.4)))
            let marker = CGPoint(x: x(standing.value), y: middle)
            context.fill(
                Path(ellipseIn: CGRect(x: marker.x - 7, y: marker.y - 7, width: 14, height: 14)),
                with: .color(Palette.surface))
            context.fill(
                Path(ellipseIn: CGRect(x: marker.x - 5, y: marker.y - 5, width: 10, height: 10)),
                with: .color(color))
        }
        .frame(height: 16)
        .accessibilityHidden(true)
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
