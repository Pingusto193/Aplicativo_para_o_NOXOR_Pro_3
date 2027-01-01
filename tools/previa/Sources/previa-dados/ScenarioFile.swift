import BandAnalytics
import BandCore
import BandDashboard
import BandDemo
import BandSync
import Foundation

/// Tudo o que as telas mostram em um cenário.
struct ScenarioFile: Encodable {
    struct GoalsJSON: Encodable {
        let steps: Int
        let sleepMinutes: Int
    }

    /// A pulseira como as telas a veem depois de sincronizar.
    struct BandJSON: Encodable {
        let name: String?
        let battery: Int?
        let isAway: Bool
        let lastSync: String?
    }

    let id: String
    let dateTitle: String
    let greeting: String
    let nowMinute: Int
    let goals: GoalsJSON
    let band: BandJSON
    let today: TodayJSON
    let sleep: SleepJSON
    let metrics: [String: [String: MetricJSON]]
    let activity: ActivityJSON

    @MainActor
    init(_ provider: MockDataProvider) async throws {
        let builder = DashboardBuilder(store: provider.store)
        let clock = provider.clock
        let day = clock.today
        let goals = Goals()

        id = provider.scenario.rawValue
        dateTitle = DateText.full(day)
        greeting = DateText.greeting(at: clock.now(), in: clock.timeZone())
        nowMinute = clock.currentMinute(of: day)
        self.goals = GoalsJSON(steps: goals.steps, sleepMinutes: goals.sleepMinutes)

        let status = provider.status
        band = BandJSON(
            name: status.name, battery: status.battery?.level, isAway: provider.scenario == .bandDisconnected,
            lastSync: status.lastSync.map {
                DateText.elapsed(since: $0, now: clock.now(), in: clock.timeZone())
            })

        today = TodayJSON(try await builder.today(day, goals: goals))
        sleep = try await SleepJSON(builder, endingAt: day)
        activity = try await ActivityJSON(builder, endingAt: day, goals: goals)

        var metrics: [String: [String: MetricJSON]] = [:]
        for metric in MetricKind.allCases {
            var periods: [String: MetricJSON] = [:]
            for period in HistoryPeriod.allCases {
                periods[period.rawValue] = MetricJSON(
                    try await builder.metric(metric, period: period, endingAt: day))
            }
            metrics[metric.rawValue] = periods
        }
        self.metrics = metrics
    }
}

extension Double {
    /// Duas casas bastam para desenhar e deixam os arquivos pequenos.
    var compact: Double { (self * 100).rounded() / 100 }
}
