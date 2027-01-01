import SwiftUI

/// Ondas que saem da pulseira enquanto o rádio está procurando. O desenho não indica direção nem distância: o
/// Bluetooth não informa a primeira, e a segunda está no sinal de cada aparelho.
struct Radar: View {
    var symbol = "applewatch.side.right"
    var color = Palette.accent
    var coreSize: CGFloat = 64

    /// Segundos que uma onda leva do centro até a borda.
    private static let travel = 2.6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate / Self.travel
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let start = coreSize / 2
                    let reach = min(size.width, size.height) / 2 - 2
                    for wave in 0..<3 {
                        let age = (time + Double(wave) / 3).truncatingRemainder(dividingBy: 1)
                        let radius = start + (reach - start) * CGFloat(age)
                        let circle = CGRect(
                            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                        // Nasce e some devagar, para a volta ao centro não ser notada.
                        let strength = min(1, age * 6) * (1 - age)
                        context.stroke(
                            Path(ellipseIn: circle), with: .color(color.opacity(0.7 * strength)), lineWidth: 2)
                        context.fill(Path(ellipseIn: circle), with: .color(color.opacity(0.07 * strength)))
                    }
                }
            }
            Image(systemName: symbol)
                .font(.system(size: coreSize * 0.42, weight: .medium))
                .foregroundStyle(color)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                .frame(width: coreSize, height: coreSize)
                .background(color.opacity(0.14), in: .circle)
        }
        .accessibilityHidden(true)
    }
}

/// O iPhone e a pulseira conversando: pontos andam entre os dois e, no fim, a linha se fecha.
struct DataFlow: View {
    enum Mode {
        /// O iPhone chama a pulseira.
        case calling
        /// A pulseira manda o histórico para o iPhone.
        case receiving
        case done
    }

    let mode: Mode

    private static let travel = 1.5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.medium) {
            device("iphone", isLit: mode != .calling)
            path
            device("applewatch.side.right", isLit: mode != .receiving)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .animation(Motion.standard, value: mode)
        .accessibilityHidden(true)
    }

    private func device(_ symbol: String, isLit: Bool) -> some View {
        Image(systemName: symbol)
            .font(.title2.weight(.medium))
            .foregroundStyle(isLit ? Palette.accent : Palette.secondaryText)
            .frame(width: 52, height: 52)
            .background(Palette.raised, in: .circle)
    }

    private var path: some View {
        ZStack {
            if mode == .done {
                DoneLine().transition(.opacity)
            } else {
                dots.transition(.opacity)
            }
        }
        .frame(maxWidth: 150)
        .frame(height: 32)
    }

    private var dots: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate / Self.travel
            Canvas { context, size in
                for dot in 0..<5 {
                    let walked = (time + Double(dot) / 5).truncatingRemainder(dividingBy: 1)
                    let place = mode == .calling ? walked : 1 - walked
                    // Cresce no meio do caminho e some nas pontas.
                    let strength = sin(walked * Double.pi)
                    let radius = 1.5 + 2.5 * CGFloat(strength)
                    let center = CGPoint(x: size.width * CGFloat(place), y: size.height / 2)
                    context.fill(
                        Path(
                            ellipseIn: CGRect(
                                x: center.x - radius, y: center.y - radius, width: radius * 2,
                                height: radius * 2)),
                        with: .color(Palette.accent.opacity(0.25 + 0.75 * strength)))
                }
            }
        }
    }
}

/// A linha se completa e uma marca salta no meio.
private struct DoneLine: View {
    @State private var isDrawn = false

    var body: some View {
        ZStack {
            Capsule()
                .fill(Palette.positive)
                .frame(height: 3)
                .scaleEffect(x: isDrawn ? 1 : 0.02)
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(Palette.onAccent, Palette.positive)
                .background(Palette.surface, in: Circle().inset(by: -3))
                .scaleEffect(isDrawn ? 1 : 0.2)
                .background { Ripple(isActive: isDrawn, color: Palette.positive) }
        }
        .onAppear { withAnimation(Motion.grow) { isDrawn = true } }
    }
}
