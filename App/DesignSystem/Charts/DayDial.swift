import BandCore
import BandDashboard
import SwiftUI

/// Mostrador de 24 horas, a assinatura visual do app: meia-noite no alto, meio-dia embaixo.
///
/// De fora para dentro: sono, passos por hora e frequência cardíaca, no mesmo relógio. Tocar, ou
/// segurar e arrastar, mostra no centro o que havia naquele horário. Ao entrar na tela, o ponteiro percorre o
/// dia desde o começo da noite e desenha cada coisa quando passa por ela.
struct DayDial: View {
    let timeline: DayTimeline
    /// Minuto atual do dia; o que vem depois aparece apagado.
    let nowMinute: Int
    let latestHeartRate: MetricSample?

    @State private var selectedMinute: Int?

    /// Onde o ponteiro começa a percorrer o dia: na primeira hora de sono, que costuma cair antes da
    /// meia-noite. A folga cobre a ponta redonda do arco.
    private var firstMinute: Double {
        min(0, Double(timeline.sleepArcs.first?.start ?? 0) - 12)
    }

    var body: some View {
        GeometryReader { proxy in
            let dial = DialGeometry(side: min(proxy.size.width, proxy.size.height))
            ZStack {
                DialFace(dial: dial, nowMinute: nowMinute)
                    // Os números das horas têm um lugar fixo, entre o anel e a borda.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                Drawing(animation: Motion.sweep) { progress in
                    let hand = firstMinute + (Double(nowMinute) - firstMinute) * progress
                    ZStack {
                        DialMarks(dial: dial, timeline: timeline)
                            .mask {
                                // A barra da hora atual fica adiante do ponteiro: o recorte termina depois dela.
                                DialSweep(dial: dial, from: firstMinute, to: hand + 60 * progress)
                            }
                        DialHand(dial: dial, minute: hand, hasLeft: progress > 0)
                    }
                }
                if let selectedMinute {
                    DialPointer(dial: dial, minute: selectedMinute)
                        .transition(.opacity)
                }
                centerReadout
                    .frame(width: dial.centerRadius * 1.72)
                    // O centro é do tamanho do traço dos batimentos: letras maiores cairiam sobre ele. Os
                    // mesmos valores estão, sem esse limite, na legenda e nos cartões.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .frame(width: dial.side, height: dial.side)
            .overlay { ChartTouchSurface { select($0.map(dial.minute(at:))) } }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 380)
        .inspectionFeedback(selectedMinute.map { $0 / 30 })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mostrador das 24 horas do dia")
        .accessibilityValue(accessibilityText)
        .accessibilityHint("Deslize para cima ou para baixo para mudar o horário")
        .accessibilityAdjustableAction { direction in
            let current = selectedMinute ?? nowMinute
            select(min(1_439, max(0, current + (direction == .increment ? 60 : -60))))
        }
        .accessibilityIdentifier("mostrador")
    }

    private func select(_ minute: Int?) {
        guard minute != selectedMinute else { return }
        withAnimation(Motion.gentle) { selectedMinute = minute }
    }

    // MARK: Centro

    @ViewBuilder private var centerReadout: some View {
        if let selectedMinute {
            let reading = timeline.reading(at: selectedMinute)
            readout(
                title: DateText.clock(selectedMinute), heartRate: reading.heartRate,
                caption: caption(for: reading))
        } else {
            readout(
                title: latestHeartRate == nil ? "Frequência cardíaca" : "Última FC",
                heartRate: latestHeartRate.map { Int($0.value.rounded()) },
                caption: latestHeartRate.map { "às \(DateText.clock($0.minuteOfDay))" } ?? "sem registro hoje")
        }
    }

    private func readout(title: String, heartRate: Int?, caption: String) -> some View {
        VStack(spacing: 1) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(Palette.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                RollingText(heartRate.map(String.init) ?? "–")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(Palette.text)
                if heartRate != nil {
                    Text("bpm")
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            Text(caption)
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func caption(for reading: DayTimeline.Reading) -> String {
        if reading.minute > nowMinute { return "ainda não chegou" }
        if let stage = reading.stage {
            return stage == .awake ? "Acordado à noite" : "Sono \(stage.title)"
        }
        let hour = reading.minute / 60
        // Sem batimentos nem passos, não dá para saber se a pessoa ficou parada ou estava sem a pulseira.
        let steps =
            reading.steps == 0 && reading.heartRate == nil
            ? "sem registro" : NumberText.count(reading.steps, "passo", "passos")
        return "\(steps)\nentre \(hour)h e \(hour + 1)h"
    }

    private var accessibilityText: String {
        guard let selectedMinute else {
            return latestHeartRate.map {
                "Última frequência cardíaca, \(Int($0.value.rounded())) batimentos por minuto às \(DateText.clock($0.minuteOfDay))"
            } ?? "Sem frequência cardíaca hoje"
        }
        let reading = timeline.reading(at: selectedMinute)
        let heart = reading.heartRate.map { "\($0) batimentos por minuto" } ?? "sem batimentos registrados"
        return "\(DateText.clock(selectedMinute)), \(heart), \(caption(for: reading))"
    }
}

// MARK: - Geometria

/// Converte minutos do dia em ângulos e define o raio de cada anel.
nonisolated struct DialGeometry: Equatable {
    let side: CGFloat

    var radius: CGFloat { side / 2 }
    var center: CGPoint { CGPoint(x: radius, y: radius) }
    var labelRadius: CGFloat { radius - 9 }
    var sleepRadius: CGFloat { radius - 28 }
    static let sleepWidth: CGFloat = 11
    var stepsBase: CGFloat { radius * 0.585 }
    var stepsTop: CGFloat { radius - 40 }
    var heartOuter: CGFloat { radius * 0.55 }
    var heartInner: CGFloat { radius * 0.4 }
    var centerRadius: CGFloat { radius * 0.38 }

    func angle(_ minute: Double) -> Angle { .degrees(minute / 1_440 * 360 - 90) }

    func point(_ minute: Double, radius: CGFloat) -> CGPoint {
        let theta = CGFloat(angle(minute).radians)
        return CGPoint(x: center.x + radius * cos(theta), y: center.y + radius * sin(theta))
    }

    /// Horário sob o dedo, arredondado a 5 minutos.
    func minute(at location: CGPoint) -> Int {
        let theta = Double(atan2(location.y - center.y, location.x - center.x))
        let degrees = theta * 180 / Double.pi + 90
        let turned = degrees < 0 ? degrees + 360 : degrees
        return min(1_435, Int(turned / 360 * 288) * 5)
    }

    func arc(from start: Double, to end: Double, radius: CGFloat) -> Path {
        Path {
            $0.addArc(
                center: center, radius: radius, startAngle: angle(start), endAngle: angle(end),
                clockwise: false)
        }
    }
}

// MARK: - Camadas

/// Trilhos e marcas de hora. Não depende dos dados.
private struct DialFace: View {
    let dial: DialGeometry
    let nowMinute: Int

    var body: some View {
        Canvas { context, _ in
            let now = Double(nowMinute)
            // Trilho do sono: apagado depois de agora.
            context.stroke(
                dial.arc(from: 0, to: now, radius: dial.sleepRadius), with: .color(Palette.raised),
                lineWidth: DialGeometry.sleepWidth)
            context.stroke(
                dial.arc(from: now, to: 1_440, radius: dial.sleepRadius),
                with: .color(Palette.raised.opacity(0.4)), lineWidth: DialGeometry.sleepWidth)

            for hour in 0..<24 {
                let minute = Double(hour * 60)
                if hour % 6 == 0 {
                    context.draw(
                        Text("\(hour)h").font(.caption2.weight(.medium)).foregroundStyle(Palette.secondaryText),
                        at: dial.point(minute, radius: dial.labelRadius))
                } else {
                    var tick = Path()
                    tick.move(to: dial.point(minute, radius: dial.labelRadius - 3))
                    tick.addLine(to: dial.point(minute, radius: dial.labelRadius + 3))
                    context.stroke(tick, with: .color(Palette.tertiaryText.opacity(0.55)), lineWidth: 1)
                }
                // Base de cada hora na faixa de passos.
                let base = dial.point(minute + 30, radius: dial.stepsBase)
                let isPast = minute < now
                context.fill(
                    Path(ellipseIn: CGRect(x: base.x - 1.2, y: base.y - 1.2, width: 2.4, height: 2.4)),
                    with: .color(Palette.tertiaryText.opacity(isPast ? 0.6 : 0.25)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Sono, passos e batimentos.
private struct DialMarks: View {
    let dial: DialGeometry
    let timeline: DayTimeline

    var body: some View {
        Canvas { context, _ in
            drawSleep(&context)
            drawSteps(&context)
            drawHeart(&context)
        }
        .accessibilityHidden(true)
    }

    private func drawSleep(_ context: inout GraphicsContext) {
        guard let first = timeline.sleepArcs.first, let last = timeline.sleepArcs.last else { return }
        for arc in timeline.sleepArcs {
            context.stroke(
                dial.arc(from: Double(arc.start), to: Double(arc.end), radius: dial.sleepRadius),
                with: .color(Palette.sleep), lineWidth: DialGeometry.sleepWidth)
        }
        // Só as pontas da noite são redondas; as interrupções ficam retas.
        for minute in [first.start, last.end] {
            let point = dial.point(Double(minute), radius: dial.sleepRadius)
            let half = DialGeometry.sleepWidth / 2
            context.fill(
                Path(ellipseIn: CGRect(x: point.x - half, y: point.y - half, width: half * 2, height: half * 2)),
                with: .color(Palette.sleep))
        }
    }

    private func drawSteps(_ context: inout GraphicsContext) {
        let height = dial.stepsTop - dial.stepsBase
        for (hour, steps) in timeline.hourlySteps.enumerated() where steps > 0 {
            let minute = Double(hour * 60 + 30)
            let length = max(4, height * CGFloat(steps) / CGFloat(timeline.peakSteps))
            var bar = Path()
            bar.move(to: dial.point(minute, radius: dial.stepsBase))
            bar.addLine(to: dial.point(minute, radius: dial.stepsBase + length))
            context.stroke(
                bar, with: .color(Palette.activity), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }

    private func drawHeart(_ context: inout GraphicsContext) {
        guard let range = timeline.heartRange else { return }
        let span = range.upperBound - range.lowerBound
        func point(_ beat: DayTimeline.Beat) -> CGPoint {
            let fraction = CGFloat((beat.value - range.lowerBound) / span)
            let radius = dial.heartInner + (dial.heartOuter - dial.heartInner) * fraction
            return dial.point(Double(beat.minute), radius: radius)
        }
        for segment in timeline.heartOutline {
            if segment.count == 1, let beat = segment.first {
                let center = point(beat)
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3)),
                    with: .color(Palette.heart))
            } else {
                var line = Path()
                line.addLines(segment.map(point))
                context.stroke(
                    line, with: .color(Palette.heart),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// Raio que acompanha o dedo.
private struct DialPointer: View {
    let dial: DialGeometry
    let minute: Int

    var body: some View {
        Canvas { context, _ in
            var line = Path()
            line.move(to: dial.point(Double(minute), radius: dial.heartInner - 2))
            line.addLine(to: dial.point(Double(minute), radius: dial.sleepRadius + 8))
            context.stroke(
                line, with: .color(Palette.text.opacity(0.85)),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            let end = dial.point(Double(minute), radius: dial.sleepRadius + 8)
            context.fill(
                Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)),
                with: .color(Palette.text))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
