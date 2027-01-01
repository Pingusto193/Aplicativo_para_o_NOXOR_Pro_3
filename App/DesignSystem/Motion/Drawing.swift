import SwiftUI

/// Entrega de 0 a 1 para um gráfico se desenhar: quando o bloco em volta entra na tela e de novo quando `id`
/// muda, como outra noite ou outro período. Dados novos do mesmo dia não redesenham nada.
struct Drawing<ID: Equatable, Content: View>: View {
    let id: ID
    var animation = Motion.draw
    /// Em quantos saltos ir de 0 a 1. Os gráficos do sistema só sabem ir de um valor a outro, todas as colunas
    /// juntas; com saltos, elas crescem em fila.
    var steps = 1
    @ViewBuilder let content: (Double) -> Content

    private struct Key: Equatable {
        let id: ID
        let visit: Int
        let isRevealed: Bool
    }

    @State private var progress = 0.0
    /// O desenho a que `progress` se refere. Até ele ser o atual, o gráfico fica em branco.
    @State private var drawn: Key?
    @Environment(\.isRevealed) private var isRevealed
    @Environment(\.stageVisit) private var visit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let key = Key(id: id, visit: visit, isRevealed: isRevealed)
        content(reduceMotion ? 1 : drawn == key ? progress : 0)
            // A volta ao começo é seca; só o desenho é animado.
            .transaction(value: key) { $0.animation = nil }
            .task(id: key) { await draw(key) }
    }

    private func draw(_ key: Key) async {
        // Voltar de uma tela de dentro não redesenha o que já estava pronto.
        guard key.isRevealed, drawn != key else { return }
        progress = 0
        drawn = key
        let count = max(1, steps)
        // O primeiro intervalo é um quadro em branco, para o desenho partir do zero.
        var wait = 0.04
        for step in 1...count {
            // Se a tela sumir no meio, a espera acaba na hora e o desenho termina: nunca fica pela metade.
            try? await Task.sleep(for: .seconds(wait))
            guard drawn == key else { return }
            withAnimation(animation) { progress = Double(step) / Double(count) }
            wait = min(Motion.step, Motion.longestQueue / Double(count))
        }
    }
}

extension Drawing where ID == Int {
    /// Um desenho que só se repete quando o bloco volta à tela.
    init(
        animation: Animation = Motion.draw, steps: Int = 1, @ViewBuilder content: @escaping (Double) -> Content
    ) {
        self.init(id: 0, animation: animation, steps: steps, content: content)
    }
}

// MARK: - Traços

/// Cortina que se abre da esquerda para a direita. A folga evita cortar pontas redondas e pontos encostados na
/// borda.
private nonisolated struct Curtain: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let area = rect.insetBy(dx: -12, dy: -12)
        let width = area.width * CGFloat(max(0, progress))
        return Path(CGRect(x: area.minX, y: area.minY, width: width, height: area.height))
    }
}

extension View {
    /// Mostra só a parte já desenhada, da esquerda para a direita.
    func wiped(_ progress: Double) -> some View {
        mask { Curtain(progress: progress) }
    }

    /// Abre-se da esquerda para a direita quando o bloco entra na tela e de novo quando `id` muda.
    func drawnFromLeading(id: some Equatable) -> some View {
        Drawing(id: id) { progress in wiped(progress) }
    }
}

/// Linha que se traça da esquerda para a direita, com um ponto na ponta que anda junto e para no último valor.
struct TracedLine: View {
    /// Trechos contínuos em coordenadas de 0 a 1; y cresce para cima.
    let segments: [[CGPoint]]
    let color: Color
    let progress: Double

    /// Espaço para o ponto não ser cortado na borda.
    private static let inset: CGFloat = 4

    var body: some View {
        ZStack {
            Trace(segments: segments, progress: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            Trace(segments: segments, progress: progress, headRadius: 6).fill(Palette.surface)
            Trace(segments: segments, progress: progress, headRadius: 4).fill(color)
        }
        .padding(Self.inset)
    }
}

/// A linha até onde já foi traçada ou, com `headRadius`, só o ponto da ponta.
private nonisolated struct Trace: Shape {
    let segments: [[CGPoint]]
    var progress: Double
    var headRadius: CGFloat?

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let drawn = visibleSegments.map { segment in
            segment.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.maxY - $0.y * rect.height) }
        }
        var path = Path()
        if let headRadius {
            guard let head = drawn.last?.last else { return path }
            path.addEllipse(
                in: CGRect(
                    x: head.x - headRadius, y: head.y - headRadius, width: headRadius * 2,
                    height: headRadius * 2))
        } else {
            for segment in drawn { path.addLines(segment) }
        }
        return path
    }

    /// Corta a linha na posição atual, calculando o ponto de corte entre as duas medições vizinhas.
    private var visibleSegments: [[CGPoint]] {
        let limit = CGFloat(min(1, max(0, progress)))
        guard limit > 0 else { return [] }
        return segments.compactMap { segment in
            var visible = Array(segment.prefix { $0.x <= limit })
            guard let before = visible.last else { return nil }
            if visible.count < segment.count {
                let after = segment[visible.count]
                let share = (limit - before.x) / (after.x - before.x)
                visible.append(CGPoint(x: limit, y: before.y + (after.y - before.y) * share))
            }
            return visible
        }
    }
}

// MARK: - Números

/// Número que gira até o valor quando o bloco entra na tela, e de um valor para o outro quando muda.
struct RollingText: View {
    let value: String
    @Environment(\.isRevealed) private var isRevealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ value: String) { self.value = value }

    /// O mesmo texto com zeros no lugar dos algarismos, para a largura não pular durante o giro.
    private var blank: String {
        String(value.map { $0.isASCII && $0.isNumber ? "0" : $0 })
    }

    var body: some View {
        Text(isRevealed || reduceMotion ? value : blank)
            .contentTransition(.numericText())
            // Os zeros de partida não são uma medição: ficam invisíveis e surgem já girando.
            .opacity(isRevealed ? 1 : 0.01)
            .animation(Motion.grow, value: isRevealed)
            .accessibilityLabel(value)
    }
}
