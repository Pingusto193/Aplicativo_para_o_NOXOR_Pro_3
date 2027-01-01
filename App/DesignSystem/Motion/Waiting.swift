import SwiftUI

/// Espera do app: um cometa dá voltas pelas marcas de um mostrador. Só aparece enquanto algo está mesmo em
/// andamento.
struct DaySpinner: View {
    var size: CGFloat = 20
    var color = Palette.accent

    /// Segundos por volta.
    private static let turn = 1.2

    var body: some View {
        let marks = size < 40 ? 12 : 24
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            let head = timeline.date.timeIntervalSinceReferenceDate / Self.turn
            Canvas { context, canvas in
                let radius = min(canvas.width, canvas.height) / 2
                let width = max(1.5, radius * 0.12)
                let outer = radius - width / 2
                let inner = radius * 0.62
                for mark in 0..<marks {
                    let place = Double(mark) / Double(marks)
                    // 0 quando a cabeça do cometa passa pela marca; perto de 1 quando ela está voltando.
                    let age = (head - place).truncatingRemainder(dividingBy: 1)
                    let strength = pow(1 - age, 2.4)
                    let angle = place * 2 * Double.pi - Double.pi / 2
                    let x = CGFloat(cos(angle))
                    let y = CGFloat(sin(angle))
                    var line = Path()
                    line.move(to: CGPoint(x: radius + x * inner, y: radius + y * inner))
                    line.addLine(to: CGPoint(x: radius + x * outer, y: radius + y * outer))
                    context.stroke(
                        line, with: .color(color.opacity(0.14 + 0.86 * strength)),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Carregando")
    }
}

/// Progresso de uma leitura: a barra cresce sem saltos e um brilho mostra que ela continua andando.
struct ProgressLine: View {
    /// De 0 a 1.
    let value: Double
    var color = Palette.accent

    private var fraction: CGFloat { CGFloat(min(1, max(0, value))) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.raised)
                Capsule()
                    .fill(color)
                    .shimmering(color: Palette.onAccent, strength: 0.35)
                    .frame(width: max(6, proxy.size.width * fraction))
            }
        }
        .frame(height: 6)
        .animation(Motion.standard, value: value)
        .accessibilityElement()
        .accessibilityLabel("Progresso")
        .accessibilityValue("\(Int(fraction * 100))%")
    }
}

/// O mesmo progresso em um anel pequeno, para caber ao lado de um texto.
struct ProgressRing: View {
    /// De 0 a 1.
    let value: Double
    var size: CGFloat = 15

    private static let width: CGFloat = 2.5

    var body: some View {
        ZStack {
            Circle().stroke(Palette.accent.opacity(0.22), lineWidth: Self.width)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0.02, value))))
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: Self.width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(Self.width / 2)
        .frame(width: size, height: size)
        .animation(Motion.standard, value: value)
        .accessibilityHidden(true)
    }
}

/// Situação de uma etapa: gira enquanto está em andamento e troca de símbolo com um pulo.
struct StepMark: View {
    /// Nulo enquanto a etapa está em andamento.
    let symbol: String?
    let color: Color

    var body: some View {
        ZStack {
            if let symbol {
                Image(systemName: symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(color)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                DaySpinner(size: 20).transition(.opacity)
            }
        }
        .frame(width: 24, height: 24)
        .animation(Motion.press, value: symbol)
    }
}

/// Título de um botão que pode estar ocupado.
struct BusyLabel: View {
    let title: String
    let isBusy: Bool
    var color = Palette.onAccent

    var body: some View {
        HStack(spacing: Spacing.small) {
            if isBusy {
                DaySpinner(size: 18, color: color)
                    .accessibilityHidden(true)
                    .transition(.scale.combined(with: .opacity))
            }
            Text(title).contentTransition(.opacity)
        }
        .animation(Motion.standard, value: isBusy)
    }
}

// MARK: - Molde do que está chegando

/// Um brilho que atravessa o conteúdo.
private struct Shimmer: ViewModifier {
    let color: Color
    let strength: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Segundos de uma travessia, com a pausa até a próxima.
    private static let period = 1.5

    func body(content: Content) -> some View {
        content.overlay {
            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate / Self.period
                    let phase = time.truncatingRemainder(dividingBy: 1)
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [color.opacity(0), color.opacity(strength), color.opacity(0)],
                            startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: proxy.size.width * 0.7)
                        .offset(x: proxy.size.width * (CGFloat(phase) * 1.9 - 0.7))
                    }
                }
                .mask { content }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// Mostra que algo está chegando: um brilho passa pelas formas.
    func shimmering(color: Color = Palette.text, strength: Double = 0.1) -> some View {
        modifier(Shimmer(color: color, strength: strength))
    }
}

/// Forma vazia no lugar de um texto ou gráfico que está chegando.
private struct Placeholder: View {
    var width: CGFloat?
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: min(Radius.inner, height / 2), style: .continuous)
            .fill(Palette.raised)
            .frame(width: width, height: height)
    }
}

/// Molde de um ou mais cartões: a forma do que vem, sem nenhum valor.
struct SkeletonCards: View {
    /// Altura do gráfico de cada cartão.
    let chartHeights: [CGFloat]

    init(_ chartHeights: CGFloat...) { self.chartHeights = chartHeights }

    var body: some View {
        VStack(spacing: Spacing.regular) {
            ForEach(Array(chartHeights.enumerated()), id: \.offset) { _, height in
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Placeholder(width: 104, height: 12)
                    Placeholder(width: 168, height: 26)
                    Placeholder(height: height)
                }
                .shimmering()
                .padding(Spacing.page)
                .cardSurface()
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Carregando")
    }
}

/// Molde da faixa de noites: colunas todas iguais, para não parecerem medições.
struct SkeletonStrip: View {
    var body: some View {
        HStack(spacing: Spacing.regular) {
            ForEach(0..<9, id: \.self) { _ in Placeholder(height: 46) }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.top, Spacing.small)
        .padding(.bottom, 44)
        .shimmering()
        .accessibilityHidden(true)
    }
}

/// Molde da tela Hoje: o trilho do mostrador com um cometa dando a volta.
struct SkeletonDial: View {
    private static let turn = 1.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Spacing.regular) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate / Self.turn
                let head = time.truncatingRemainder(dividingBy: 1) * 1_440
                Canvas { context, canvas in
                    let dial = DialGeometry(side: min(canvas.width, canvas.height))
                    context.stroke(
                        dial.arc(from: 0, to: 1_440, radius: dial.sleepRadius), with: .color(Palette.raised),
                        lineWidth: DialGeometry.sleepWidth)
                    // A cauda some aos poucos atrás da cabeça.
                    for piece in 0..<24 {
                        let end = head - Double(piece) * 14
                        context.stroke(
                            dial.arc(from: end - 15, to: end, radius: dial.sleepRadius),
                            with: .color(Palette.accent.opacity(0.75 * (1 - Double(piece) / 24))),
                            lineWidth: DialGeometry.sleepWidth)
                    }
                    for hour in 0..<24 {
                        let base = dial.point(Double(hour * 60 + 30), radius: dial.stepsBase)
                        context.fill(
                            Path(ellipseIn: CGRect(x: base.x - 1.2, y: base.y - 1.2, width: 2.4, height: 2.4)),
                            with: .color(Palette.tertiaryText.opacity(0.4)))
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 380)
            HStack(spacing: Spacing.large) {
                ForEach(0..<3, id: \.self) { _ in Placeholder(height: 30) }
            }
            .shimmering()
        }
        .padding(.vertical, Spacing.small)
        .accessibilityElement()
        .accessibilityLabel("Carregando o seu dia")
    }
}
