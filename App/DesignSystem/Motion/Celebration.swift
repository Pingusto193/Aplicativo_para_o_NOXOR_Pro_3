import SwiftUI

/// Quadro de uma onda que se abre.
private nonisolated struct RippleFrame {
    var scale = 0.5
    var opacity = 0.0
}

/// Ondas que se abrem a partir de um ponto, duas vezes, e param. Chamam o olho para algo que acabou de
/// chegar.
struct Ripple: View {
    /// A onda sai quando passa a ser verdadeiro.
    let isActive: Bool
    var color = Palette.accent
    /// Segundos até a primeira onda, para ela esperar outra animação terminar.
    var delay = 0.0

    @State private var count = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let wait = max(0.01, delay)
        Circle()
            .stroke(color, lineWidth: 1.5)
            .keyframeAnimator(initialValue: RippleFrame(), trigger: count) { ring, frame in
                ring.scaleEffect(frame.scale).opacity(frame.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    LinearKeyframe(0.5, duration: wait)
                    CubicKeyframe(2.6, duration: 1)
                    MoveKeyframe(0.5)
                    CubicKeyframe(2.6, duration: 1)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: wait)
                    MoveKeyframe(0.8)
                    CubicKeyframe(0, duration: 1)
                    MoveKeyframe(0.8)
                    CubicKeyframe(0, duration: 1)
                }
            }
            .onChange(of: isActive) { if isActive, !reduceMotion { count += 1 } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Papel picado de quando a meta é cumprida. Cai uma vez e some.
struct Confetti: View {
    private nonisolated struct Piece {
        /// Velocidade inicial e posição, em frações do tamanho da tela.
        let start = CGFloat.random(in: -0.08...0.08)
        let sideways = CGFloat.random(in: -0.42...0.42)
        let upward = CGFloat.random(in: 0.25...0.7)
        let size = CGFloat.random(in: 5...10)
        let spin = Double.random(in: -9...9)
        let delay = Double.random(in: 0...0.18)
        let color = [
            Palette.activity, Palette.sleep, Palette.heart, Palette.variability, Palette.oxygen, Palette.accent,
        ].randomElement() ?? Palette.accent
    }

    /// De onde o papel sai, em frações da largura e da altura.
    var origin = UnitPoint(x: 0.5, y: 0.3)
    let finish: () -> Void

    private static let duration = 2.6
    private static let gravity: CGFloat = 0.7

    @State private var pieces = (0..<80).map { _ in Piece() }
    @State private var begin = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(begin)
            Canvas { context, size in
                for piece in pieces { draw(piece, at: elapsed - piece.delay, in: size, &context) }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            begin = Date()
            try? await Task.sleep(for: .seconds(Self.duration))
            finish()
        }
    }

    private func draw(_ piece: Piece, at time: Double, in size: CGSize, _ context: inout GraphicsContext) {
        guard time > 0, time < Self.duration else { return }
        let t = CGFloat(time)
        let x = origin.x + piece.start + piece.sideways * t * 0.8
        let y = origin.y - piece.upward * t + Self.gravity * t * t / 2
        // Some no último terço do caminho.
        let fading = min(1, max(0, (Self.duration - time) / (Self.duration * 0.35)))
        var layer = context
        layer.opacity = fading
        layer.translateBy(x: x * size.width, y: y * size.height)
        layer.rotate(by: .radians(piece.spin * time))
        // O giro em torno do próprio eixo, visto de lado, encolhe a largura.
        let flip = abs(CGFloat(cos(piece.spin * time * 0.7))) * 0.8 + 0.2
        let shape = CGRect(
            x: -piece.size * flip / 2, y: -piece.size / 3, width: piece.size * flip, height: piece.size * 0.66)
        layer.fill(Path(roundedRect: shape, cornerRadius: 1.5), with: .color(piece.color))
    }
}
