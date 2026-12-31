import Foundation

/// De onde veio um dado. O app nunca mistura procedências sem mostrar isso.
public enum DataOrigin: String, Codable, CaseIterable, Sendable {
    /// Registrado pela pulseira e baixado do histórico dela.
    case deviceHistory = "device_history"
    /// Medição feita sob demanda, com o app conectado.
    case deviceLive = "device_live"
    /// Calculado pelo aplicativo a partir de medições da pulseira.
    case derived
    /// Fictício, gerado pelo modo demonstração.
    case demo

    public var label: String {
        switch self {
        case .deviceHistory: "Histórico da pulseira"
        case .deviceLive: "Medição ao vivo"
        case .derived: "Calculado pelo app"
        case .demo: "Dado demonstrativo"
        }
    }
}

/// Confiança que o app atribui a uma medição isolada.
public enum SampleQuality: Int, Codable, CaseIterable, Sendable {
    /// Dentro da faixa fisiológica plausível.
    case plausible = 0
    /// Recebida corretamente, porém fora da faixa plausível: fica guardada, mas não entra nas médias.
    case outOfRange = 1
}

/// Estágio de validação, com os mesmos rótulos usados na documentação do projeto.
public enum ValidationStage: String, Codable, CaseIterable, Sendable {
    case planned
    case inDevelopment
    case implemented
    case testedWithSyntheticData
    case testedInSimulator
    case validatedOnPhone
    case validatedWithBand
    case blocked

    public var label: String {
        switch self {
        case .planned: "Planejada"
        case .inDevelopment: "Em desenvolvimento"
        case .implemented: "Implementada"
        case .testedWithSyntheticData: "Testada com dados sintéticos"
        case .testedInSimulator: "Testada em simulador"
        case .validatedOnPhone: "Validada em iPhone físico"
        case .validatedWithBand: "Validada com NOXOR Pro 3"
        case .blocked: "Bloqueada"
        }
    }
}
