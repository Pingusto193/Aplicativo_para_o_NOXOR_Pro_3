import SwiftUI

/// O mostrador como desenho: a marca do app, na abertura e nas boas-vindas. Não tem número nem medida e não
/// representa dado algum.
struct DayMark: View {
    /// Quanto já foi desenhado, de 0 a 1, no sentido do relógio a partir do alto.
    let progress: Double
    /// Com algo em andamento, um cometa dá voltas pelo anel de fora.
    var isWaiting = false

    private static let bars: [(hour: Int, height: CGFloat)] = [
        (7, 0.35), (8, 0.8), (9, 0.45), (10, 0.3), (12, 0.65), (13, 0.4), (15, 0.3), (17, 0.55), (18, 1),
        (19, 0.6), (20, 0.3),
    ]
    /// Até onde o ponteiro anda: o começo da noite.
    private static let lastMinute = 1_290.0

    var body: some View {
        GeometryReader { proxy in
            let dial = DialGeometry(side: min(proxy.size.width, proxy.size.height))
            ZStack {
                face(dial)
                marks(dial).mask { DialSweep(dial: dial, from: 0, to: Self.lastMinute * progress) }
                DialHand(dial: dial, minute: Self.lastMinute * progress)
                    .opacity(progress > 0 ? 1 : 0)
                if isWaiting { comet(dial).transition(.opacity) }
            }
            .frame(width: dial.side, height: dial.side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func face(_ dial: DialGeometry) -> some View {
        Canvas { context, _ in
            context.stroke(
                dial.arc(from: 0, to: 1_440, radius: dial.sleepRadius), with: .color(Palette.raised),
                lineWidth: DialGeometry.sleepWidth)
            for hour in 0..<24 {
                let base = dial.point(Double(hour * 60 + 30), radius: dial.stepsBase)
                context.fill(
                    Path(ellipseIn: CGRect(x: base.x - 1.2, y: base.y - 1.2, width: 2.4, height: 2.4)),
                    with: .color(Palette.tertiaryText.opacity(0.6)))
            }
        }
    }

    private func marks(_ dial: DialGeometry) -> some View {
        Canvas { context, _ in
            context.stroke(
                dial.arc(from: 20, to: 420, radius: dial.sleepRadius), with: .color(Palette.sleep),
                style: StrokeStyle(lineWidth: DialGeometry.sleepWidth, lineCap: .round))
            for bar in Self.bars {
                let minute = Double(bar.hour * 60 + 30)
                let top = dial.stepsBase + (dial.stepsTop - dial.stepsBase) * bar.height
                var path = Path()
                path.move(to: dial.point(minute, radius: dial.stepsBase))
                path.addLine(to: dial.point(minute, radius: top))
                context.stroke(
                    path, with: .color(Palette.activity), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
            context.stroke(
                wave(dial), with: .color(Palette.heart),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }

    /// Ondulação decorativa entre os dois raios da faixa cardíaca.
    private func wave(_ dial: DialGeometry) -> Path {
        var line = Path()
        line.addLines(
            stride(from: 0, through: 1_260, by: 15).map { minute in
                let phase = Double(minute) / 1_440 * 2 * Double.pi
                let height = 0.45 - 0.35 * cos(phase) + 0.14 * sin(phase * 7)
                let span = dial.heartOuter - dial.heartInner
                return dial.point(Double(minute), radius: dial.heartInner + span * CGFloat(height))
            })
        return line
    }

    private func comet(_ dial: DialGeometry) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate / 1.4
            let head = time.truncatingRemainder(dividingBy: 1) * 1_440
            Canvas { context, _ in
                for piece in 0..<20 {
                    let end = head - Double(piece) * 14
                    context.stroke(
                        dial.arc(from: end - 15, to: end, radius: dial.labelRadius),
                        with: .color(Palette.accent.opacity(0.9 * (1 - Double(piece) / 20))),
                        style: StrokeStyle(lineWidth: 3))
                }
            }
        }
    }
}

// MARK: - Peças do mostrador em movimento

/// Recorte que revela o mostrador no sentido do relógio, entre dois horários.
struct DialSweep: View {
    let dial: DialGeometry
    /// Em minutos do dia; pode começar antes da meia-noite.
    let from: Double
    let to: Double

    private var turn: CGFloat { CGFloat(min(1, max(0, (to - from) / 1_440))) }

    var body: some View {
        Circle()
            .trim(from: 0, to: turn)
            .stroke(style: StrokeStyle(lineWidth: dial.radius, lineCap: .butt))
            .rotationEffect(.degrees(from / 1_440 * 360 - 90))
            .padding(dial.radius / 2)
    }
}

/// Ponteiro do horário atual. É desenhado na meia-noite e girado, para andar em arco e não em linha reta.
struct DialHand: View {
    let dial: DialGeometry
    let minute: Double
    /// Muda para verdadeiro quando o ponteiro parte. Ao chegar, duas ondas saem da ponta dele e param.
    var hasLeft = false

    var body: some View {
        let top = CGPoint(x: dial.radius, y: dial.radius - dial.sleepRadius)
        ZStack {
            Ripple(isActive: hasLeft, color: Palette.text, delay: Motion.sweepTime - 0.2)
                .frame(width: 18, height: 18)
                .position(top)
            Capsule()
                .fill(Palette.text)
                .frame(width: 2, height: 20)
                .position(top)
        }
        .frame(width: dial.side, height: dial.side)
        .rotationEffect(.degrees(minute / 1_440 * 360))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
