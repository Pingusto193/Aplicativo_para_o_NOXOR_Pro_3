import Foundation

/// Situações fictícias para explorar e testar o app sem pulseira.
public enum DemoScenario: String, CaseIterable, Identifiable, Sendable {
    case typicalDay
    case poorSleep
    case goodRecovery
    case lowActivity
    case longHistory
    case noData
    case bandDisconnected

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .typicalDay: "Dia normal"
        case .poorSleep: "Sono ruim"
        case .goodRecovery: "Boa recuperação"
        case .lowActivity: "Pouca atividade"
        case .longHistory: "Histórico extenso"
        case .noData: "Ausência de dados"
        case .bandDisconnected: "Pulseira desconectada"
        }
    }

    public var summary: String {
        switch self {
        case .typicalDay: "45 dias de uso regular, com uma noite e um dia comuns."
        case .poorSleep: "Última noite curta e interrompida, com HRV mais baixa."
        case .goodRecovery: "Noite longa e estável, FC de repouso baixa e HRV alta."
        case .lowActivity: "Três dias seguidos com poucos passos."
        case .longHistory: "Mais de um ano de dados, para os gráficos longos."
        case .noData: "Como o app aparece antes da primeira sincronização."
        case .bandDisconnected: "Dados até ontem, com a pulseira fora de alcance."
        }
    }

    public var symbolName: String {
        switch self {
        case .typicalDay: "sun.max"
        case .poorSleep: "moon.zzz"
        case .goodRecovery: "arrow.up.heart"
        case .lowActivity: "figure.seated.side"
        case .longHistory: "calendar"
        case .noData: "tray"
        case .bandDisconnected: "wifi.slash"
        }
    }

    var historyDays: Int {
        switch self {
        case .noData: 0
        case .longHistory: 400
        default: 45
        }
    }
}
