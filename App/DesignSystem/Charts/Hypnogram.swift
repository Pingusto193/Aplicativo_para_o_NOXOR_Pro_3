import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// Hipnograma: uma faixa por estágio, com o tempo na horizontal. Segurar e arrastar mostra o
/// trecho sob o dedo.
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
        var cursor = session.startMinute
        return session.segments.enumerated().map { index, segment in
            defer { cursor += segment.minutes }
            return Block(id: index, stage: segment.stage, start: cursor, minutes: segment.minutes)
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
        .sensoryFeedback(.selection, trigger: selected)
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
                Text("Segure e arraste para ver cada trecho")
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
            Canvas { context, size in
                func x(_ minute: Int) -> CGFloat { CGFloat(Double(minute - start) / span) * size.width }
                func middle(_ stage: SleepStage) -> CGFloat {
                    (CGFloat(stage.lane) + 0.5) * Self.laneHeight
                }
                for lane in 0..<4 {
                    let y = (CGFloat(lane) + 0.5) * Self.laneHeight
                    context.fill(
                        Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(Palette.hairline))
                }
                // Ligações entre estágios vizinhos, para o olho seguir a noite.
                for (current, next) in zip(blocks, blocks.dropFirst()) {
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
            .contentShape(.rect)
            .gesture(
                LongPressGesture(minimumDuration: 0.15)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { value in
                        guard case .second(true, let drag?) = value else { return }
                        let minute = start + Int(Double(drag.location.x / width) * span)
                        selected = blocks.last { $0.start <= minute }?.id ?? blocks.first?.id
                    }
                    .onEnded { _ in withAnimation(Motion.gentle) { selected = nil } }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hipnograma")
        .accessibilityValue(accessibilityText)
        .accessibilityIdentifier("hipnograma")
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
