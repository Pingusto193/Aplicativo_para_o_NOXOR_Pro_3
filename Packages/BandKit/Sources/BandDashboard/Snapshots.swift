import BandAnalytics
import BandCore
import BandPersistence
import Foundation

public enum HistoryPeriod: String, CaseIterable, Identifiable, Hashable, Sendable {
    case today, week, month, quarter, year

    public var id: String { rawValue }

    public var days: Int {
        switch self {
        case .today: 1
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .year: 365
        }
    }

    public var title: String {
        switch self {
        case .today: "Hoje"
        case .week: "7 dias"
        case .month: "30 dias"
        case .quarter: "90 dias"
        case .year: "1 ano"
        }
    }

    /// Como citar o período anterior em uma comparação.
    public var previousTitle: String {
        switch self {
        case .today: "ontem"
        case .week: "7 dias anteriores"
        case .month: "30 dias anteriores"
        case .quarter: "90 dias anteriores"
        case .year: "ano anterior"
        }
    }

    public func range(endingAt day: LocalDay) -> DayRange { DayRange(endingAt: day, count: days) }
}

public struct Goals: Hashable, Codable, Sendable {
    public var steps: Int
    public var sleepMinutes: Int

    public init(steps: Int = 8_000, sleepMinutes: Int = 480) {
        self.steps = steps
        self.sleepMinutes = sleepMinutes
    }
}

/// Tudo o que a tela Hoje mostra.
public struct TodaySnapshot: Sendable {
    public var day: LocalDay
    /// Noite que terminou hoje.
    public var night: SleepSession?
    /// Última noite registrada nos dias anteriores, para quando a de hoje ainda não chegou.
    public var previousNight: SleepSession?
    public var usualSleepMinutes: Double?
    public var heartRate: [MetricSample]
    public var restingHeartRate: RestingHeartRate?
    public var hrv: [MetricSample]
    public var hrvWeek: [DayPoint]
    public var stress: [MetricSample]
    public var oxygen: [MetricSample]
    public var activity: DailyActivitySummary?
    /// Passos por hora, de 0h a 23h.
    public var hourlySteps: [Int]
    public var stepsWeek: [DayPoint]
    public var recovery: RecoveryAssessment
    public var recoveryVersion: String
    public var recoverySummary: String
    public var insights: [Insight]

    public var latestHeartRate: MetricSample? { heartRate.last { $0.quality == .plausible } }

    /// Nenhuma medição hoje nem noite recente: a tela mostra a orientação inicial.
    public var isEmpty: Bool {
        night == nil && previousNight == nil && heartRate.isEmpty && hrv.isEmpty && stress.isEmpty
            && oxygen.isEmpty && activity == nil && stepsWeek.isEmpty
    }
}

/// Evolução de uma grandeza escalar.
public struct MetricHistory: Sendable {
    public var metric: MetricKind
    public var period: HistoryPeriod
    public var range: DayRange
    /// Medições individuais, apenas no período de um dia.
    public var samples: [MetricSample]
    public var buckets: [SeriesBucket]
    public var bucketSize: BucketSize
    public var average: Double?
    public var minimum: Double?
    public var maximum: Double?
    public var measurementCount: Int
    public var daysWithData: Int
    public var comparison: PeriodComparison?
    /// Só para a frequência cardíaca.
    public var resting: [SeriesBucket]
    public var restingAverage: Double?
    public var restingComparison: PeriodComparison?

    public var isEmpty: Bool { measurementCount == 0 }
}

public struct SleepHistory: Sendable {
    public var period: HistoryPeriod
    public var range: DayRange
    public var nights: [SleepSession]
    /// Minutos dormidos.
    public var buckets: [SeriesBucket]
    public var bucketSize: BucketSize
    public var averageMinutes: Double?
    public var averageStageMinutes: [SleepStage: Double]
    public var comparison: PeriodComparison?
    public var regularity: SleepRegularity?
    /// Noites da janela de regularidade (14 dias).
    public var regularityNights: [SleepSession]
}

/// Uma noite com o que foi medido durante o sono.
public struct NightDetail: Sendable {
    public var session: SleepSession
    public var naps: [SleepSession]
    public var heartRate: [MetricPoint]
    public var averageHeartRate: Double?
    public var restingHeartRate: RestingHeartRate?
    public var hrv: Double?
    public var minimumOxygen: Double?
    /// Mediana das noites anteriores, em minutos.
    public var usualMinutes: Double?
}

public struct ActivityHistory: Sendable {
    public var period: HistoryPeriod
    public var range: DayRange
    /// Resumo do último dia do período.
    public var latest: DailyActivitySummary?
    public var hourlySteps: [Int]
    public var days: [DailyActivitySummary]
    public var stepBuckets: [SeriesBucket]
    public var bucketSize: BucketSize
    /// Médias por dia completo (hoje ainda está em andamento e só entra se for o único dia).
    public var averageSteps: Double?
    public var averageDistance: Double?
    public var averageEnergy: Double?
    public var totalSteps: Int
    public var goalDays: Int
    public var comparison: PeriodComparison?

    public var isEmpty: Bool { days.isEmpty }
}
