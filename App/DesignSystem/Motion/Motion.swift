import SwiftUI

/// O ritmo do app. Toda animação sai daqui, para as telas se moverem como uma coisa só.
///
/// Movimento sem fim só existe enquanto algo está mesmo acontecendo: carregar, buscar, sincronizar ou
/// medir. Em repouso a tela fica parada e não gasta bateria.
nonisolated enum Motion {
    /// Trocas pequenas: cor, símbolo, seleção.
    static let gentle = Animation.easeInOut(duration: 0.25)
    /// O que muda de lugar ou de tamanho.
    static let standard = Animation.spring(duration: 0.42, bounce: 0.12)
    /// Resposta ao dedo.
    static let press = Animation.spring(duration: 0.3, bounce: 0.4)
    /// Um bloco que entra na tela.
    static let entrance = Animation.spring(duration: 0.6, bounce: 0.2)
    /// Um traço que se desenha do começo ao fim.
    static let draw = Animation.timingCurve(0.35, 0, 0.2, 1, duration: 1.1)
    /// O ponteiro do mostrador percorrendo o dia.
    static let sweep = Animation.timingCurve(0.45, 0.05, 0.2, 1, duration: sweepTime)
    static let sweepTime = 1.4
    /// Barras, pontos e anéis que crescem até o valor, passando um pouco do ponto antes de assentar.
    static let grow = Animation.spring(duration: 0.75, bounce: 0.28)
    /// Itens que entram em fila dentro de um mesmo desenho. O ritmo de cada um é calculado em `cascade`.
    static let queue = Animation.linear(duration: 0.9)

    /// Espera entre um item e o próximo, em segundos.
    static let step = 0.055
    /// Fila mais longa que isto cansa: com muitos itens, a espera entre eles diminui.
    static let longestQueue = 0.45
    /// Tempo mínimo do molde de carregamento, em segundos, para ele não virar uma piscada.
    private static let shortestWait = 0.4

    /// Espera o que falta para o molde de carregamento completar o tempo mínimo na tela.
    static func finishWait(since start: ContinuousClock.Instant) async {
        let left = Duration.seconds(shortestWait) - (ContinuousClock.now - start)
        if left > .zero { try? await Task.sleep(for: left) }
    }

    /// Quanto do item já apareceu quando a fila inteira está em `progress`, de 0 a 1. Cada um começa um pouco
    /// depois do anterior e passa de leve do alvo antes de assentar.
    static func cascade(_ progress: Double, item: Int, of count: Int) -> Double {
        let share = 0.55
        let start = count > 1 ? Double(item) / Double(count - 1) * (1 - share) : 0
        let rest = min(1, max(0, (progress - start) / share)) - 1
        let overshoot = 1.2
        return 1 + (overshoot + 1) * rest * rest * rest + overshoot * rest * rest
    }
}
