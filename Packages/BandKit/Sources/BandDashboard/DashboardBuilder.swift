import BandAnalytics
import BandCore
import BandPersistence
import Foundation

/// Lê o banco, aplica as análises e devolve o conteúdo pronto de cada tela.
///
/// As telas não fazem contas nem consultas; por isso este código é testado sem interface.
public struct DashboardBuilder: Sendable {
    private let store: HealthStore
    private let recoveryModel: any RecoveryModel
    private let insightEngine: InsightEngine

    public init(
        store: HealthStore, recoveryModel: any RecoveryModel = BaselineRecoveryModel(),
        insightEngine: InsightEngine = InsightEngine()
    ) {
        self.store = store
        self.recoveryModel = recoveryModel
        self.insightEngine = insightEngine
    }

    /// Valores fora da faixa fisiológica continuam no banco e na exportação, mas não nas telas.
    private func plausible(_ metric: MetricKind, in range: DayRange) async throws -> [MetricSample] {
        try await store.samples(metric, in: range).filter { $0.quality == .plausible }
    }

    // MARK: Hoje

    public func today(_ day: LocalDay, goals: Goals) async throws -> TodaySnapshot {
        let only = DayRange(first: day, last: day)
        // 28 dias de base, mais hoje.
        let context = DayRange(endingAt: day, count: PersonalBaseline.windowDays + 1)
        let extended = DayRange(first: context.first.adding(days: -1), last: day)

        let nights = try await store.sleep(in: context)
        let heartPoints = try await store.points(.heartRate, in: extended)
        let hrvPoints = try await store.points(.heartRateVariability, in: extended)
        let activity = try await store.dailyActivity(in: context)

        let resting = RestingHeartRate.series(points: heartPoints, nights: nights, in: context)
        let restingPoints = resting.map { DayPoint(day: $0.day, value: $0.value) }
        let sleepPoints = nights.map { DayPoint(day: $0.day, value: Double($0.asleepMinutes)) }
        let stepPoints = activity.map { DayPoint(day: $0.day, value: Double($0.steps)) }
        let nightlyHRV = NightlyHRV.series(points: hrvPoints, nights: nights)
        let hrvDaily = try await store.dailySummaries(
            .heartRateVariability, in: DayRange(endingAt: day, count: 7))

        let recovery = recoveryModel.assess(
            RecoveryInput(
                day: day,
                history: [
                    .heartRateVariability: nightlyHRV, .restingHeartRate: restingPoints,
                    .sleepDuration: sleepPoints,
                ]))
        let night = nights.last { $0.day == day }
        return TodaySnapshot(
            day: day, night: night,
            previousNight: night == nil ? nights.last { $0.day >= day.adding(days: -7) } : nil,
            usualSleepMinutes: Statistics.median(sleepPoints.filter { $0.day != day }.map(\.average)),
            heartRate: try await plausible(.heartRate, in: only),
            restingHeartRate: resting.last { $0.day == day },
            hrv: try await plausible(.heartRateVariability, in: only),
            hrvWeek: hrvDaily.map(Self.point), stress: try await plausible(.stress, in: only),
            oxygen: try await plausible(.oxygenSaturation, in: only),
            activity: activity.last { $0.day == day },
            hourlySteps: Self.hourly(try await store.activity(in: only)),
            stepsWeek: stepPoints.filter { $0.day > day.adding(days: -7) }, recovery: recovery,
            recoveryVersion: recoveryModel.version, recoverySummary: recoveryModel.summary,
            insights: insightEngine.insights(
                for: InsightContext(
                    today: day, sleepMinutes: sleepPoints, restingHeartRate: restingPoints,
                    steps: stepPoints, stepGoal: goals.steps)))
    }

    // MARK: Saúde

    public func metric(
        _ metric: MetricKind, period: HistoryPeriod, endingAt day: LocalDay
    ) async throws -> MetricHistory {
        let range = period.range(endingAt: day)
        let size = BucketSize.suited(to: range.count)
        let summaries = try await store.dailySummaries(metric, in: range)
        let completed = Self.completed(summaries, today: day, period: period, day: \.day)

        // O período anterior termina onde o atual (sem hoje) começa.
        let previousRange =
            period == .today
            ? range.previous : DayRange(endingAt: day.adding(days: -1), count: period.days).previous
        let previous = try await store.dailySummaries(metric, in: previousRange)

        var history = MetricHistory(
            metric: metric, period: period, range: range,
            samples: period == .today ? try await plausible(metric, in: range) : [],
            buckets: DaySeries.buckets(summaries.map(Self.point), size: size, in: range),
            bucketSize: size, average: Statistics.mean(completed.map(\.average)),
            minimum: summaries.map(\.minimum).min(), maximum: summaries.map(\.maximum).max(),
            measurementCount: summaries.reduce(0) { $0 + $1.count }, daysWithData: summaries.count,
            comparison: PeriodComparison(
                current: completed.map(\.average), previous: previous.map(\.average),
                periodDays: period.days),
            resting: [], restingAverage: nil, restingComparison: nil)

        if metric == .heartRate {
            let extended = DayRange(first: previousRange.first.adding(days: -1), last: range.last)
            let resting = RestingHeartRate.series(
                points: try await store.points(.heartRate, in: extended),
                nights: try await store.sleep(in: extended),
                in: DayRange(first: previousRange.first, last: range.last))
            let current = resting.filter { range.contains($0.day) }
            history.resting = DaySeries.buckets(
                current.map { DayPoint(day: $0.day, value: $0.value) }, size: size, in: range)
            history.restingAverage = Statistics.mean(current.map(\.value))
            history.restingComparison = PeriodComparison(
                current: current.map(\.value),
                previous: resting.filter { previousRange.contains($0.day) }.map(\.value),
                periodDays: period.days)
        }
        return history
    }

    // MARK: Sono

    public func sleep(period: HistoryPeriod, endingAt day: LocalDay) async throws -> SleepHistory {
        let range = period.range(endingAt: day)
        let size = BucketSize.suited(to: range.count)
        let regularityRange = DayRange(endingAt: day, count: SleepRegularity.windowDays)
        let widest = DayRange(first: min(range.previous.first, regularityRange.first), last: day)
        let all = try await store.sleep(in: widest)
        let nights = all.filter { range.contains($0.day) }
        let minutes = nights.map { Double($0.asleepMinutes) }

        var stages: [SleepStage: Double] = [:]
        for stage in SleepStage.allCases {
            stages[stage] = Statistics.mean(nights.map { Double($0.minutes(in: stage)) })
        }
        return SleepHistory(
            period: period, range: range, nights: nights,
            buckets: DaySeries.buckets(
                nights.map { DayPoint(day: $0.day, value: Double($0.asleepMinutes)) }, size: size, in: range),
            bucketSize: size, averageMinutes: Statistics.mean(minutes), averageStageMinutes: stages,
            comparison: PeriodComparison(
                current: minutes,
                previous: all.filter { range.previous.contains($0.day) }.map { Double($0.asleepMinutes) },
                periodDays: period.days),
            regularity: SleepRegularity(nights: all, endingAt: day),
            regularityNights: all.filter { regularityRange.contains($0.day) })
    }

    /// Detalhe da noite em que a pessoa acordou em `day`.
    public func night(on day: LocalDay) async throws -> NightDetail? {
        let previous = DayRange(first: day.adding(days: -PersonalBaseline.windowDays), last: day.adding(days: -1))
        let sessions = try await store.sleep(in: DayRange(first: day, last: day), includingNaps: true)
        guard let session = sessions.first(where: { !$0.isNap }) else { return nil }
        let window = DayRange(first: day.adding(days: -1), last: day)
        let isDuring = { (start: Date) in start >= session.start && start < session.end }

        let heart = try await store.points(.heartRate, in: window)
        let hrv = try await store.points(.heartRateVariability, in: window)
        // Só horas inteiramente dentro do sono: a mínima de uma hora parcial pode ser de vigília.
        let oxygen = try await plausible(.oxygenSaturation, in: window).filter {
            isDuring($0.start) && $0.start.addingTimeInterval($0.duration) <= session.end
        }
        let earlier = try await store.sleep(in: previous).map { Double($0.asleepMinutes) }
        let during = heart.filter { isDuring($0.start) }
        return NightDetail(
            session: session, naps: sessions.filter(\.isNap), heartRate: during,
            averageHeartRate: Statistics.mean(during.map(\.value)),
            restingHeartRate: RestingHeartRate(day: day, points: heart, night: session),
            hrv: NightlyHRV.value(points: hrv, night: session),
            minimumOxygen: oxygen.compactMap { $0.minimum ?? $0.value }.min(),
            usualMinutes: Statistics.median(earlier))
    }

    /// Minutos dormidos por dia, para a faixa de seleção de noites.
    public func sleepMinutes(in range: DayRange) async throws -> [DayPoint] {
        try await store.sleep(in: range).map { DayPoint(day: $0.day, value: Double($0.asleepMinutes)) }
    }

    // MARK: Atividade

    public func activity(
        period: HistoryPeriod, endingAt day: LocalDay, goals: Goals
    ) async throws -> ActivityHistory {
        let range = period.range(endingAt: day)
        let size = BucketSize.suited(to: range.count)
        let days = try await store.dailyActivity(in: range)
        let completed = Self.completed(days, today: day, period: period, day: \.day)
        let previousRange =
            period == .today
            ? range.previous : DayRange(endingAt: day.adding(days: -1), count: period.days).previous
        let previous = try await store.dailyActivity(in: previousRange)
        return ActivityHistory(
            period: period, range: range, latest: days.last { $0.day == day },
            hourlySteps: Self.hourly(try await store.activity(in: DayRange(first: day, last: day))),
            days: days,
            stepBuckets: DaySeries.buckets(
                days.map { DayPoint(day: $0.day, value: Double($0.steps)) }, size: size, in: range),
            bucketSize: size, averageSteps: Statistics.mean(completed.map { Double($0.steps) }),
            averageDistance: Statistics.mean(completed.map(\.distanceMeters)),
            averageEnergy: Statistics.mean(completed.map(\.activeEnergy)),
            totalSteps: days.reduce(0) { $0 + $1.steps },
            goalDays: days.filter { $0.steps >= goals.steps }.count,
            // Comparar o dia em andamento com ontem inteiro seria enganoso.
            comparison: period == .today
                ? nil
                : PeriodComparison(
                    current: completed.map { Double($0.steps) }, previous: previous.map { Double($0.steps) },
                    periodDays: period.days))
    }

    // MARK: Apoio

    private static func point(_ summary: DailyMetricSummary) -> DayPoint {
        DayPoint(
            day: summary.day, average: summary.average, minimum: summary.minimum, maximum: summary.maximum)
    }

    /// Em períodos de vários dias, o dia em andamento não entra nas médias: ele ainda não tem a
    /// parte que falta e puxaria o resultado. Se for o único, é melhor do que nada.
    private static func completed<T>(
        _ items: [T], today: LocalDay, period: HistoryPeriod, day: KeyPath<T, LocalDay>
    ) -> [T] {
        guard period != .today else { return items }
        let earlier = items.filter { $0[keyPath: day] < today }
        return earlier.isEmpty ? items : earlier
    }

    static func hourly(_ intervals: [ActivityInterval]) -> [Int] {
        var hours = [Int](repeating: 0, count: 24)
        for interval in intervals { hours[min(23, interval.minuteOfDay / 60)] += interval.steps }
        return hours
    }
}
