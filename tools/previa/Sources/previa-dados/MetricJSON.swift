import BandAnalytics
import BandCore
import BandDashboard
import BandPersistence

/// Evolução de uma grandeza em um período.
struct MetricJSON: Encodable {
    /// Só no período de um dia.
    let samples: [SampleJSON]
    let series: SeriesJSON
    let average: Double?
    let minimum: Double?
    let maximum: Double?
    let measurements: Int
    let daysWithData: Int
    let comparison: ComparisonJSON?
    let resting: [[Double]]
    let restingAverage: Double?
    let restingComparison: ComparisonJSON?

    init(_ history: MetricHistory) {
        samples = history.samples.map(SampleJSON.init)
        series = SeriesJSON(history.buckets, range: history.range, size: history.bucketSize)
        average = history.average?.compact
        minimum = history.minimum?.compact
        maximum = history.maximum?.compact
        measurements = history.measurementCount
        daysWithData = history.daysWithData
        comparison = ComparisonJSON(history.comparison)
        resting = history.resting.map { [$0.position, $0.average.compact] }
        restingAverage = history.restingAverage?.compact
        restingComparison = ComparisonJSON(history.restingComparison)
    }
}

struct ActivityJSON: Encodable {
    struct Period: Encodable {
        let series: SeriesJSON
        let averageSteps: Double?
        let averageDistance: Double?
        let averageEnergy: Double?
        let totalSteps: Int
        let comparison: ComparisonJSON?
        /// Passos de cada dia, para contar os que cumpriram a meta que a pessoa escolher.
        let dailySteps: [Int]
    }

    let stepsForActiveHour: Int
    let periods: [String: Period]

    init(_ builder: DashboardBuilder, endingAt day: LocalDay, goals: Goals) async throws {
        stepsForActiveHour = DailyActivitySummary.stepsForActiveHour
        var periods: [String: Period] = [:]
        for period in HistoryPeriod.allCases where period != .today {
            let history = try await builder.activity(period: period, endingAt: day, goals: goals)
            periods[period.rawValue] = Period(
                series: SeriesJSON(history.stepBuckets, range: history.range, size: history.bucketSize),
                averageSteps: history.averageSteps?.compact, averageDistance: history.averageDistance?.compact,
                averageEnergy: history.averageEnergy?.compact, totalSteps: history.totalSteps,
                comparison: ComparisonJSON(history.comparison), dailySteps: history.days.map(\.steps))
        }
        self.periods = periods
    }
}
