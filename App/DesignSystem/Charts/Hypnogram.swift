import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Hipnograma: uma faixa por estágio, com o tempo na horizontal. Tocar, ou segurar e arrastar,
/// mostra o trecho sob o dedo. Cada noite se desenha do começo ao fim, na ordem em que foi dormida.
struct Hypnogram: View {
    let session: SleepSession

    @State private var selected: Int?

    private struct Block: Identifiable {
        let id: Int
        let stage: SleepStage
        let start: Int
        let minutes: Int
        var end: Int { start + minutes }
    }

    private nonisolated static let laneHeight: CGFloat = 38
    private static let labelWidth: CGFloat = 70

    private var blocks: [Block] {
        // Pelo horário de cada trecho, e não pela soma das durações: se a pulseira mandar um
        // estágio desconhecido, ele vira uma lacuna em vez de deslocar o resto da noite.
        session.segments.enumerated().map { index, segment in
            let offset = Int((segment.start.timeIntervalSince(session.start) / 60).rounded())
            return Block(
                id: index, stage: segment.stage, start: session.startMinute + offset, minutes: segment.minutes)
        }
    }

    var body: some View {
        let blocks = blocks
        VStack(alignment: .leading, spacing: Spacing.medium) {
            readout(blocks)
            HStack(spacing: 0) {
                laneLabels
                plot(blocks)
            }
            .frame(height: Self.laneHeight * 4)
            timeAxis
        }
        .inspectionFeedback(selected)
        .chartTextSize()
    }

    // MARK: Leitura

    private func readout(_ blocks: [Block]) -> some View {
        HStack(spacing: Spacing.small) {
            if let block = blocks.first(where: { $0.id == selected }) {
                LegendKey(shape: .arc, color: block.stage.color)
                Text("\(block.stage.title), \(DurationText.minutes(Double(block.minutes)))")
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.text)
                Text("\(DateText.clock(block.start)) às \(DateText.clock(block.end))")
                    .foregroundStyle(Palette.secondaryText)
            } else {
                Text("Toque ou segure para ver cada trecho")
                    .foregroundStyle(Palette.tertiaryText)
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(minHeight: 18, alignment: .leading)
        .accessibilityHidden(true)
    }

    private var laneLabels: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([SleepStage.awake, .rem, .light, .deep], id: \.self) { stage in
                Text(stage.title)
                    .font(.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: Self.labelWidth, height: Self.laneHeight, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Desenho

    private func plot(_ blocks: [Block]) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let span = Double(max(1, session.inBedMinutes))
            let start = session.startMinute
            ZStack {
                lanes
                Drawing(id: session.id) { progress in
                    drawing(of: blocks, from: start, span: span)
                        .wiped(progress)
                        .overlay { TraceCursor(progress: progress).fill(Palette.secondaryText) }
                }
            }
            .overlay {
                ChartTouchSurface { location in
                    let minute = location.map { start + Int(Double($0.x / width) * span) }
                    let block = minute.flatMap { minute in blocks.last { $0.start <= minute } ?? blocks.first }
                    if block?.id != selected { selected = block?.id }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hipnograma")
        .accessibilityValue(accessibilityText)
        .accessibilityIdentifier("hipnograma")
    }

    private var lanes: some View {
        Canvas { context, size in
            for lane in 0..<4 {
                let y = (CGFloat(lane) + 0.5) * Self.laneHeight
                context.fill(
                    Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(Palette.hairline))
            }
        }
    }

    private func drawing(of blocks: [Block], from start: Int, span: Double) -> some View {
        Canvas { context, size in
            func x(_ minute: Int) -> CGFloat { CGFloat(Double(minute - start) / span) * size.width }
            func middle(_ stage: SleepStage) -> CGFloat {
                (CGFloat(stage.lane) + 0.5) * Self.laneHeight
            }
            // Ligações entre estágios vizinhos, para o olho seguir a noite.
            for (current, next) in zip(blocks, blocks.dropFirst()) where current.end >= next.start {
                var link = Path()
                link.move(to: CGPoint(x: x(next.start), y: middle(current.stage)))
                link.addLine(to: CGPoint(x: x(next.start), y: middle(next.stage)))
                context.stroke(link, with: .color(Palette.tertiaryText.opacity(0.35)), lineWidth: 1.5)
            }
            for block in blocks {
                let rect = CGRect(
                    x: x(block.start), y: middle(block.stage) - 9, width: max(3, x(block.end) - x(block.start)),
                    height: 18)
                let isDimmed = selected != nil && selected != block.id
                context.fill(
                    Path(roundedRect: rect, cornerRadius: min(5, rect.width / 2)),
                    with: .color(block.stage.color.opacity(isDimmed ? 0.35 : 1)))
            }
        }
    }

    private var accessibilityText: String {
        let parts = SleepStage.displayOrder.compactMap { stage -> String? in
            let minutes = session.minutes(in: stage)
            return minutes > 0 ? "\(stage.title), \(DurationText.minutes(Double(minutes)))" : nil
        }
        return "Das \(DateText.clock(session.startMinute)) às \(DateText.clock(session.endMinute)). "
            + parts.joined(separator: "; ")
    }

    // MARK: Eixo

    /// Horas cheias, de duas em duas, sem encostar nas pontas.
    private var timeAxis: some View {
        GeometryReader { proxy in
            let span = Double(max(1, session.inBedMinutes))
            let start = session.startMinute
            let first = Int((Double(start) / 120).rounded(.up)) * 120
            ForEach(Array(stride(from: first, through: session.endMinute, by: 120)), id: \.self) { minute in
                let position = Double(minute - start) / span
                if position > 0.03, position < 0.97 {
                    Text(DateText.clock(minute))
                        .font(Typography.axis)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize()
                        .position(x: proxy.size.width * position, y: 7)
                }
            }
        }
        .frame(height: 14)
        .padding(.leading, Self.labelWidth)
        .accessibilityHidden(true)
    }
}

/// Fio que vai na frente do desenho da noite e encolhe até sumir no fim.
private nonisolated struct TraceCursor: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard progress > 0, progress < 1 else { return Path() }
        let height = rect.height * CGFloat(min(1, (1 - progress) * 4))
        let x = rect.minX + rect.width * CGFloat(progress)
        return Path(CGRect(x: x - 0.75, y: rect.midY - height / 2, width: 1.5, height: height))
    }
}
