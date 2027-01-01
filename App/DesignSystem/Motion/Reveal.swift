import SwiftUI

// MARK: - Avisos para o conteúdo

private nonisolated struct RevealedKey: EnvironmentKey {
    static let defaultValue = true
}

private nonisolated struct StageOpenKey: EnvironmentKey {
    static let defaultValue = true
}

private nonisolated struct StageVisitKey: EnvironmentKey {
    static let defaultValue = 0
}

private nonisolated struct RevealQueueKey: EnvironmentKey {
    static let defaultValue: RevealQueue? = nil
}

extension EnvironmentValues {
    /// O bloco em volta já entrou na tela. Gráficos se desenham e números giram quando isto muda. Fora de um
    /// bloco vale sempre verdadeiro: o conteúdo aparece pronto.
    nonisolated var isRevealed: Bool {
        get { self[RevealedKey.self] }
        set { self[RevealedKey.self] = newValue }
    }

    /// Falso enquanto a abertura cobre as telas: nada se anima escondido.
    nonisolated var isStageOpen: Bool {
        get { self[StageOpenKey.self] }
        set { self[StageOpenKey.self] = newValue }
    }

    /// Muda a cada vez que a pessoa entra na aba: as entradas acontecem de novo.
    nonisolated var stageVisit: Int {
        get { self[StageVisitKey.self] }
        set { self[StageVisitKey.self] = newValue }
    }

    /// Fila da página, para os blocos não entrarem todos ao mesmo tempo.
    nonisolated var revealQueue: RevealQueue? {
        get { self[RevealQueueKey.self] }
        set { self[RevealQueueKey.self] = newValue }
    }
}

// MARK: - Fila

/// Faz os blocos que entram juntos começarem um depois do outro, de cima para baixo.
final class RevealQueue {
    private var waiting: [(place: CGPoint, start: () -> Void)] = []

    func add(at place: CGPoint, start: @escaping () -> Void) {
        waiting.append((place, start))
        // Quem chega antes de a tarefa começar entra na mesma fila.
        guard waiting.count == 1 else { return }
        Task {
            // Um quadro com tudo escondido, para a entrada partir de lá; os vizinhos ganham tempo de chegar.
            try? await Task.sleep(for: .milliseconds(40))
            let batch = waiting.sorted { ($0.place.y, $0.place.x) < ($1.place.y, $1.place.x) }
            waiting = []
            let step = min(Motion.step, Motion.longestQueue / Double(batch.count))
            for item in batch {
                item.start()
                try? await Task.sleep(for: .seconds(step))
            }
        }
    }
}

// MARK: - Entrada de um bloco

/// Onde um bloco está em relação à parte visível da rolagem.
nonisolated enum RevealPlace: Equatable, Sendable {
    case unknown
    case hidden
    case visible(CGPoint)

    /// Quanto do bloco precisa aparecer para ele começar a entrar.
    private static let margin: CGFloat = 36

    init(_ proxy: GeometryProxy) {
        let origin = proxy.frame(in: .global).origin
        // Em passos de 8 pontos: a rolagem não precisa avisar a cada ponto.
        let place = CGPoint(x: origin.x.rounded(), y: (origin.y / 8).rounded() * 8)
        guard let window = proxy.bounds(of: .scrollView(axis: .vertical)) else {
            self = .visible(place)
            return
        }
        let height = proxy.size.height
        let overlap = min(window.maxY, height) - max(window.minY, 0)
        self = overlap >= min(Self.margin, height / 2) ? .visible(place) : .hidden
    }
}

/// De onde o bloco vem.
enum RevealStyle {
    /// De baixo, crescendo de leve. É a entrada dos cartões.
    case rise
    /// Do lado, para linhas de uma lista.
    case slide
}

/// O bloco aparece com um movimento curto e avisa o que está dentro que já pode se desenhar.
private struct Reveal: ViewModifier {
    let style: RevealStyle

    /// Não é observado de propósito: muda a cada passo da rolagem e não deve redesenhar nada.
    private final class Tracker {
        var place = RevealPlace.unknown
        var isOnScreen = false
        var isWaiting = false
    }

    @State private var isRevealed = false
    @State private var tracker = Tracker()
    @Environment(\.isStageOpen) private var isStageOpen
    @Environment(\.stageVisit) private var visit
    @Environment(\.revealQueue) private var queue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isAtRest = isRevealed || reduceMotion
        content
            .environment(\.isRevealed, isRevealed)
            // Nunca zero: o que tem opacidade zero some para o VoiceOver, e um cartão que ainda não foi
            // alcançado pela rolagem precisa existir para ele.
            .opacity(isRevealed ? 1 : 0.01)
            .scaleEffect(isAtRest || style == .slide ? 1 : 0.95)
            .offset(x: isAtRest || style == .rise ? 0 : 22, y: isAtRest || style == .slide ? 0 : 30)
            .onGeometryChange(for: RevealPlace.self) { proxy in
                RevealPlace(proxy)
            } action: { place in
                tracker.place = place
                update()
            }
            .onChange(of: isStageOpen) { update() }
            .onChange(of: visit) {
                isRevealed = false
                update()
            }
            .onAppear {
                tracker.isOnScreen = true
                update()
                insistIfUnknown()
            }
            .onDisappear {
                tracker.isOnScreen = false
                tracker.isWaiting = false
            }
    }

    private func update() {
        guard isStageOpen, tracker.isOnScreen, !tracker.isWaiting, !isRevealed,
            case .visible(let place) = tracker.place
        else { return }
        tracker.isWaiting = true
        let start = {
            tracker.isWaiting = false
            guard tracker.isOnScreen else { return }
            withAnimation(reduceMotion ? Motion.gentle : Motion.entrance) { isRevealed = true }
        }
        if let queue { queue.add(at: place, start: start) } else { start() }
    }

    /// Se o sistema não disser onde o bloco está, ele aparece assim mesmo: nenhuma medição pode ficar
    /// invisível por causa de uma animação.
    private func insistIfUnknown() {
        guard tracker.place == .unknown else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard tracker.place == .unknown else { return }
            tracker.place = .visible(.zero)
            update()
        }
    }
}

/// Item de uma lista que mora dentro de um bloco.
private struct Cascade: ViewModifier {
    let index: Int
    @Environment(\.isRevealed) private var isRevealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isRevealed ? 1 : 0.01)
            .offset(y: isRevealed || reduceMotion ? 0 : 16)
            .animation(Motion.entrance.delay(0.12 + Double(min(index, 8)) * Motion.step), value: isRevealed)
    }
}

private struct SinkOnScroll: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isStill = reduceMotion
        content.visualEffect { effect, proxy in
            let window = proxy.bounds(of: .scrollView(axis: .vertical))
            let hidden = max(0, window?.minY ?? 0) / max(1, proxy.size.height)
            let share = isStill ? 0 : min(1, hidden)
            return effect
                .scaleEffect(1 - share * 0.25, anchor: .bottom)
                .opacity(1 - share * 0.5)
        }
    }
}

private struct VisitCounter: ViewModifier {
    let isSelected: Bool
    @State private var visit = 0

    func body(content: Content) -> some View {
        content
            .environment(\.stageVisit, visit)
            .onChange(of: isSelected) { if isSelected { visit += 1 } }
    }
}

private struct AfterReveal: ViewModifier {
    let isWanted: Bool
    let action: () -> Void
    @Environment(\.isRevealed) private var isRevealed

    func body(content: Content) -> some View {
        content.task(id: isRevealed && isWanted) {
            guard isRevealed, isWanted else { return }
            guard (try? await Task.sleep(for: .seconds(0.95))) != nil else { return }
            action()
        }
    }
}

extension View {
    /// Entra na tela com um movimento curto, na vez dele, e de novo a cada visita à aba. Os cartões já fazem
    /// isso sozinhos.
    func reveal(_ style: RevealStyle = .rise) -> some View { modifier(Reveal(style: style)) }

    /// Recua e some aos poucos quando sai por cima da tela.
    func sinksOnScroll() -> some View { modifier(SinkOnScroll()) }

    /// Conta as visitas a uma aba: voltar a ela repete as entradas.
    func countsVisits(isSelected: Bool) -> some View { modifier(VisitCounter(isSelected: isSelected)) }

    /// Faz algo quando o bloco em volta já entrou e os gráficos dele terminaram de se desenhar.
    func afterReveal(when isWanted: Bool, _ action: @escaping () -> Void) -> some View {
        modifier(AfterReveal(isWanted: isWanted, action: action))
    }

    /// Dentro de um bloco, os itens de uma lista entram um depois do outro.
    func cascade(_ index: Int) -> some View { modifier(Cascade(index: index)) }
}
