import BandAnalytics
import BandCore
import BandDashboard

/// Uma noite: os trechos na ordem em que aconteceram e as contas do app.
struct NightJSON: Encodable {
    /// Minutos em relação à meia-noite do dia de acordar; negativo antes dela.
    let start: Int
    let end: Int
    let asleepMinutes: Int
    let inBedMinutes: Int
    let efficiency: Double?
    let awakenings: Int
    /// Estágio, minuto de início e duração.
    let segments: [Segment]
    let stages: [String: Int]

    struct Segment: Encodable {
        let stage: SleepStage
        let start: Int
        let minutes: Int

        func encode(to encoder: Encoder) throws {
            var list = encoder.unkeyedContainer()
            try list.encode(stage.rawValue)
            try list.encode(start)
            try list.encode(minutes)
        }
    }

    init(_ night: SleepSession) {
        start = night.startMinute
        end = night.endMinute
        asleepMinutes = night.asleepMinutes
        inBedMinutes = night.inBedMinutes
        efficiency = night.efficiency?.compact
        awakenings = night.awakenings
        segments = night.segments.map {
            let offset = Int(($0.start.timeIntervalSince(night.start) / 60).rounded())
            return Segment(stage: $0.stage, start: night.startMinute + offset, minutes: $0.minutes)
        }
        stages = Dictionary(
            uniqueKeysWithValues: SleepStage.allCases.map { ($0.rawValue, night.minutes(in: $0)) })
    }
}

struct NightDetailJSON: Encodable {
    let title: String
    let night: NightJSON
    let averageHeartRate: Double?
    let restingHeartRate: Double?
    let hrv: Double?
    let minimumOxygen: Double?
    let usualMinutes: Double?

    init(_ detail: NightDetail, today: LocalDay) {
        title = DateText.relative(detail.session.day, today: today)
        night = NightJSON(detail.session)
        averageHeartRate = detail.averageHeartRate?.compact
        restingHeartRate = detail.restingHeartRate?.value.compact
        hrv = detail.hrv?.compact
        minimumOxygen = detail.minimumOxygen?.compact
        usualMinutes = detail.usualMinutes?.compact
    }
}

struct SleepJSON: Encodable {
    /// Um dia da faixa de noites.
    struct Cell: Encodable {
        let day: Int
        let initial: String
        let number: Int
        let name: String
        let minutes: Double?
    }

    struct Period: Encodable {
        let series: SeriesJSON
        let nights: Int
        let averageMinutes: Double?
        let averageStages: [String: Double]
        let comparison: ComparisonJSON?
    }

    struct Regularity: Encodable {
        struct Night: Encodable {
            let day: Int
            let start: Int
            let end: Int
        }

        let rating: String?
        let deviation: Double?
        let averageStart: Double?
        let averageEnd: Double?
        let nights: [Night]
        /// Iniciais dos dias da janela, da mais antiga para hoje.
        let initials: [String]
        let first: Int
        let minimumNights: Int
    }

    /// Dias na faixa de noites, como na tela do app.
    private static let stripDays = 30

    let strip: [Cell]
    let nights: [String: NightDetailJSON]
    let periods: [String: Period]
    let regularity: Regularity

    init(_ builder: DashboardBuilder, endingAt day: LocalDay) async throws {
        let range = DayRange(endingAt: day, count: Self.stripDays)
        let points = try await builder.sleepMinutes(in: range)
        let minutes = Dictionary(points.map { ($0.day, $0.average) }, uniquingKeysWith: { first, _ in first })
        strip =
            points.isEmpty
            ? []
            : range.days.map {
                Cell(
                    day: $0.daysSinceEpoch, initial: DateText.weekdayInitial($0), number: $0.day,
                    name: DateText.full($0), minutes: minutes[$0])
            }

        var nights: [String: NightDetailJSON] = [:]
        for point in points {
            if let detail = try await builder.night(on: point.day) {
                nights[String(point.day.daysSinceEpoch)] = NightDetailJSON(detail, today: day)
            }
        }
        self.nights = nights

        var periods: [String: Period] = [:]
        for period in HistoryPeriod.allCases where period != .today {
            let history = try await builder.sleep(period: period, endingAt: day)
            periods[period.rawValue] = Period(
                series: SeriesJSON(history.buckets, range: history.range, size: history.bucketSize),
                nights: history.nights.count, averageMinutes: history.averageMinutes?.compact,
                averageStages: Dictionary(
                    uniqueKeysWithValues: history.averageStageMinutes.map { ($0.key.rawValue, $0.value.compact) }),
                comparison: ComparisonJSON(history.comparison))
        }
        self.periods = periods

        let week = try await builder.sleep(period: .week, endingAt: day)
        let window = DayRange(endingAt: day, count: SleepRegularity.windowDays)
        regularity = Regularity(
            rating: week.regularity?.rating.label, deviation: week.regularity?.deviation.compact,
            averageStart: week.regularity?.averageStartMinute.compact,
            averageEnd: week.regularity?.averageEndMinute.compact,
            nights: week.regularityNights.map {
                Regularity.Night(day: $0.day.daysSinceEpoch, start: $0.startMinute, end: $0.endMinute)
            },
            initials: window.days.map { DateText.weekdayInitial($0) }, first: window.first.daysSinceEpoch,
            minimumNights: SleepRegularity.minimumNights)
    }
}
