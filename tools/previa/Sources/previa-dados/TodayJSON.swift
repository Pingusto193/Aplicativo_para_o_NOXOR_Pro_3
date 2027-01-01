import BandAnalytics
import BandCore
import BandDashboard
import BandPersistence

struct TodayJSON: Encodable {
    struct Activity: Encodable {
        let steps: Int
        let distanceMeters: Double
        let energy: Double
        let activeHours: Int

        init?(_ summary: DailyActivitySummary?) {
            guard let summary else { return nil }
            steps = summary.steps
            distanceMeters = summary.distanceMeters.rounded()
            energy = summary.activeEnergy.compact
            activeHours = summary.activeHours
        }
    }

    struct Missing: Encodable {
        let when: String
        let asleepMinutes: Int
    }

    struct WeekPoint: Encodable {
        /// Posição na semana, de 0 a 6.
        let slot: Int
        let average: Double
    }

    struct InsightJSON: Encodable {
        let topic: String
        let title: String
        let detail: String
        let method: String
    }

    let isEmpty: Bool
    let night: NightJSON?
    let previousNight: Missing?
    let usualSleepMinutes: Double?
    let heartRate: [SampleJSON]
    let restingHeartRate: Double?
    let hrvWeek: [WeekPoint]
    let stress: [SampleJSON]
    let oxygen: [SampleJSON]
    let activity: Activity?
    let hourlySteps: [Int]
    let dial: DialJSON
    let recovery: RecoveryJSON
    let insights: [InsightJSON]

    init(_ today: TodaySnapshot) {
        isEmpty = today.isEmpty
        night = today.night.map(NightJSON.init)
        previousNight = today.previousNight.map {
            Missing(when: DateText.relative($0.day, today: today.day), asleepMinutes: $0.asleepMinutes)
        }
        usualSleepMinutes = today.usualSleepMinutes?.compact
        heartRate = today.heartRate.map(SampleJSON.init)
        restingHeartRate = today.restingHeartRate?.value.compact
        let week = DayRange(endingAt: today.day, count: 7)
        hrvWeek = today.hrvWeek.filter { week.contains($0.day) }.map {
            WeekPoint(slot: week.first.days(until: $0.day), average: $0.average.compact)
        }
        stress = today.stress.map(SampleJSON.init)
        oxygen = today.oxygen.map(SampleJSON.init)
        activity = Activity(today.activity)
        hourlySteps = today.hourlySteps
        dial = DialJSON(
            DayTimeline(night: today.night, heartRate: today.heartRate, hourlySteps: today.hourlySteps))
        recovery = RecoveryJSON(today)
        insights = today.insights.map {
            InsightJSON(topic: $0.topic.rawValue, title: $0.title, detail: $0.detail, method: $0.method)
        }
    }
}

/// O mostrador das 24 horas, já calculado pelo `DayTimeline` do app.
struct DialJSON: Encodable {
    let sleepArcs: [[Int]]
    /// Cada trecho é uma lista de pares minuto e valor.
    let heartOutline: [[[Double]]]
    let heartRange: [Double]?
    let peakSteps: Int

    init(_ timeline: DayTimeline) {
        sleepArcs = timeline.sleepArcs.map { [$0.start, $0.end] }
        heartOutline = timeline.heartOutline.map { $0.map { [Double($0.minute), $0.value.compact] } }
        heartRange = timeline.heartRange.map { [$0.lowerBound.compact, $0.upperBound.compact] }
        peakSteps = timeline.peakSteps
    }
}

struct RecoveryJSON: Encodable {
    struct Signal: Encodable {
        let signal: String
        let title: String
        let value: Double
        let low: Double
        let high: Double
        let center: Double
        let position: String
        let positionLabel: String
    }

    let state: String
    let collected: Int?
    let required: Int?
    let signals: [Signal]
    let version: String
    let summary: String

    init(_ today: TodaySnapshot) {
        version = today.recoveryVersion
        summary = today.recoverySummary
        switch today.recovery {
        case .learning(let collected, let required):
            state = "learning"
            self.collected = collected
            self.required = required
            signals = []
        case .missingLastNight:
            state = "missingLastNight"
            collected = nil
            required = nil
            signals = []
        case .standings(let standings):
            state = "standings"
            collected = nil
            required = nil
            signals = standings.map {
                Signal(
                    signal: $0.signal.rawValue, title: $0.signal.title, value: $0.value.compact,
                    low: $0.baseline.typicalRange.lowerBound.compact,
                    high: $0.baseline.typicalRange.upperBound.compact, center: $0.baseline.center.compact,
                    position: $0.position.rawValue, positionLabel: $0.position.label)
            }
        }
    }
}
