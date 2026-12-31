import BandCore
import Foundation

/// Sinais usados para falar de recuperação. Novos sinais (por exemplo, carga de treino) entram
/// aqui sem mudar as telas.
public enum RecoverySignal: String, CaseIterable, Hashable, Sendable {
    case heartRateVariability
    case restingHeartRate
    case sleepDuration

    public var title: String {
        switch self {
        case .heartRateVariability: "HRV durante o sono"
        case .restingHeartRate: "FC de repouso"
        case .sleepDuration: "Tempo de sono"
        }
    }

    /// Menor variação considerada relevante. Sem isso, uma pessoa muito regular veria alertas
    /// por diferenças que a pulseira nem consegue medir.
    var minimumSpread: Double {
        switch self {
        case .heartRateVariability: 4
        case .restingHeartRate: 2
        case .sleepDuration: 30
        }
    }
}

/// Faixa habitual da própria pessoa, calculada com os dias anteriores.
public struct PersonalBaseline: Hashable, Sendable {
    public static let windowDays = 28
    public static let minimumDays = 14

    public let center: Double
    public let typicalRange: ClosedRange<Double>
    public let dayCount: Int

    /// Mediana ± desvio robusto dos 28 dias anteriores a `day`, que não entra na conta.
    public init?(_ signal: RecoverySignal, history: [DayPoint], before day: LocalDay) {
        let window = DayRange(endingAt: day.adding(days: -1), count: Self.windowDays)
        let values = history.filter { window.contains($0.day) }.map(\.average)
        guard values.count >= Self.minimumDays, let center = Statistics.median(values),
            let deviation = Statistics.robustDeviation(values)
        else { return nil }
        let spread = max(deviation, signal.minimumSpread)
        self.center = center
        self.typicalRange = (center - spread)...(center + spread)
        self.dayCount = values.count
    }
}

/// Um sinal comparado com o habitual da pessoa.
public struct SignalStanding: Hashable, Sendable, Identifiable {
    public enum Position: String, Hashable, Sendable {
        case below, typical, above

        public var label: String {
            switch self {
            case .below: "abaixo do habitual"
            case .typical: "dentro do habitual"
            case .above: "acima do habitual"
            }
        }
    }

    public var id: RecoverySignal { signal }
    public let signal: RecoverySignal
    public let value: Double
    public let baseline: PersonalBaseline
    public let position: Position

    public init(signal: RecoverySignal, value: Double, baseline: PersonalBaseline) {
        self.signal = signal
        self.value = value
        self.baseline = baseline
        position =
            value < baseline.typicalRange.lowerBound
            ? .below : value > baseline.typicalRange.upperBound ? .above : .typical
    }
}

/// Resultado do indicador de recuperação. De propósito, não existe caso com percentual: nenhum
/// cálculo deste app tem validação que justifique resumir a recuperação em um número.
public enum RecoveryAssessment: Hashable, Sendable {
    /// Ainda aprendendo o habitual da pessoa.
    case learning(daysCollected: Int, daysRequired: Int)
    /// Há histórico, mas faltam os dados da última noite.
    case missingLastNight
    case standings([SignalStanding])
}

public struct RecoveryInput: Sendable {
    public var day: LocalDay
    public var history: [RecoverySignal: [DayPoint]]

    public init(day: LocalDay, history: [RecoverySignal: [DayPoint]]) {
        self.day = day
        self.history = history
    }
}

/// Um modelo de recuperação. A versão aparece na tela e muda sempre que a fórmula mudar, para
/// que resultados de versões diferentes nunca sejam comparados como se fossem iguais.
public protocol RecoveryModel: Sendable {
    var version: String { get }
    var summary: String { get }
    func assess(_ input: RecoveryInput) -> RecoveryAssessment
}

/// Versão inicial: compara cada sinal com o habitual da própria pessoa, sem combiná-los.
public struct BaselineRecoveryModel: RecoveryModel {
    public let version = "0.1"
    public let summary =
        "Compara HRV, FC de repouso e tempo de sono da última noite com a mediana dos seus 28 dias anteriores."

    public init() {}

    public func assess(_ input: RecoveryInput) -> RecoveryAssessment {
        var standings: [SignalStanding] = []
        var mostDays = 0
        var hasBaseline = false
        for signal in RecoverySignal.allCases {
            let history = input.history[signal] ?? []
            let window = DayRange(
                endingAt: input.day.adding(days: -1), count: PersonalBaseline.windowDays)
            mostDays = max(mostDays, history.filter { window.contains($0.day) }.count)
            guard let baseline = PersonalBaseline(signal, history: history, before: input.day) else {
                continue
            }
            hasBaseline = true
            if let value = history.first(where: { $0.day == input.day })?.average {
                standings.append(SignalStanding(signal: signal, value: value, baseline: baseline))
            }
        }
        if !standings.isEmpty { return .standings(standings) }
        return hasBaseline
            ? .missingLastNight
            : .learning(daysCollected: mostDays, daysRequired: PersonalBaseline.minimumDays)
    }
}
