import SwiftUI

/// Coração que bate no ritmo medido: uma batida na tela para cada batimento que a pulseira informou. Sem
/// valor não há batida, só ondas de busca.
struct BeatingHeart: View {
    /// O sensor está ligado.
    let isActive: Bool
    /// Lido a cada batida, para o ritmo mudar sem recomeçar a contagem.
    let rate: () -> Int?

    @State private var beat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSearching: Bool { isActive && rate() == nil }

    var body: some View {
        ZStack {
            if isSearching {
                Radar(symbol: "heart.fill", color: Palette.heart, coreSize: 96)
                    .transition(.opacity)
            } else {
                BeatRing(beat: beat)
                heart.transition(.opacity)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 210, maxHeight: 210)
        .animation(Motion.standard, value: isSearching)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: beat)
        .task(id: isActive) { await keepBeating() }
        .accessibilityHidden(true)
    }

    private var heart: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 64))
            .foregroundStyle(Palette.heart)
            .keyframeAnimator(initialValue: 1.0, trigger: beat) { heart, scale in
                heart.scaleEffect(scale)
            } keyframes: { _ in
                // Aperta, solta e repica: as duas fases de um batimento.
                KeyframeTrack {
                    CubicKeyframe(1.2, duration: 0.1)
                    CubicKeyframe(0.96, duration: 0.13)
                    CubicKeyframe(1.07, duration: 0.1)
                    CubicKeyframe(1, duration: 0.15)
                }
            }
    }

    private func keepBeating() async {
        guard isActive, !reduceMotion else { return }
        while !Task.isCancelled {
            if let current = rate(), current > 0 {
                beat += 1
                try? await Task.sleep(for: .seconds(60 / Double(current)))
            } else {
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
}

/// Anel que se solta do coração a cada batida.
private struct BeatRing: View {
    let beat: Int

    private nonisolated struct Frame {
        var scale = 0.45
        var opacity = 0.0
    }

    var body: some View {
        Circle()
            .stroke(Palette.heart, lineWidth: 2)
            .keyframeAnimator(initialValue: Frame(), trigger: beat) { ring, frame in
                ring.scaleEffect(frame.scale).opacity(frame.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(0.45)
                    CubicKeyframe(1, duration: 0.6)
                }
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0.55)
                    CubicKeyframe(0, duration: 0.6)
                }
            }
    }
}

/// Traço dos valores recentes. Cada valor novo entra pela direita e empurra os outros.
struct LiveTrail: View {
    let values: [Int]

    private var base: Double {
        let low = Double(values.min() ?? 0)
        let high = Double(values.max() ?? 0)
        return (low + high) / 2 - span / 2
    }

    /// Variações pequenas continuam parecendo pequenas.
    private var span: Double {
        Double(max(12, (values.max() ?? 0) - (values.min() ?? 0)))
    }

    var body: some View {
        ZStack {
            TrailShape(values: values, count: Double(values.count), base: base, span: span)
                .stroke(Palette.heart, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            TrailShape(values: values, count: Double(values.count), base: base, span: span, headRadius: 5)
                .fill(Palette.heart)
        }
        .padding(5)
        .animation(.easeInOut(duration: 0.5), value: values)
        .accessibilityHidden(true)
    }
}

private nonisolated struct TrailShape: Shape {
    let values: [Int]
    /// Quantos valores ocupam a largura. Durante a animação fica entre dois inteiros, e a ponta da linha anda do
    /// valor anterior até o novo.
    var count: Double
    var base: Double
    var span: Double
    var headRadius: CGFloat?

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(count, AnimatablePair(base, span)) }
        set {
            count = newValue.first
            base = newValue.second.first
            span = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        guard values.count > 1, count > 1, span > 0 else { return Path() }
        let last = count - 1
        var points: [CGPoint] = []
        for (index, value) in values.enumerated() {
            let position = Double(index)
            if position <= last {
                points.append(place(position / last, Double(value), in: rect))
            } else if index > 0 {
                let previous = Double(values[index - 1])
                let share = last - Double(index - 1)
                if share > 0 { points.append(place(1, previous + (Double(value) - previous) * share, in: rect)) }
                break
            }
        }
        var path = Path()
        if let headRadius {
            guard let head = points.last else { return path }
            path.addEllipse(
                in: CGRect(
                    x: head.x - headRadius, y: head.y - headRadius, width: headRadius * 2,
                    height: headRadius * 2))
        } else {
            path.addLines(points)
        }
        return path
    }

    private func place(_ x: Double, _ value: Double, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: rect.minX + rect.width * CGFloat(x), y: rect.maxY - rect.height * CGFloat((value - base) / span))
    }
}
