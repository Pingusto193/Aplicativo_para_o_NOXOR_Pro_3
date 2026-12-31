import BandCore
import Foundation

/// Variação dos horários de dormir e acordar nas últimas noites.
public struct SleepRegularity: Hashable, Sendable {
    public static let windowDays = 14
    public static let minimumNights = 5

    public enum Rating: String, Hashable, Sendable {
        case steady, moderate, irregular

        public var label: String {
            switch self {
            case .steady: "Muito regular"
            case .moderate: "Regular"
            case .irregular: "Irregular"
            }
        }
    }

    public let nightCount: Int
    /// Desvio-padrão, em minutos.
    public let bedtimeDeviation: Double
    public let wakeDeviation: Double
    /// Minutos relativos à meia-noite do dia de acordar (negativo antes da meia-noite).
    public let averageStartMinute: Double
    public let averageEndMinute: Double

    /// Um número só: média quadrática dos dois desvios.
    public var deviation: Double {
        ((bedtimeDeviation * bedtimeDeviation + wakeDeviation * wakeDeviation) / 2).squareRoot()
    }

    /// Convenção do app, não uma classificação clínica: até 30 min, até 60 min, acima disso.
    public var rating: Rating {
        switch deviation {
        case ..<30: .steady
        case ..<60: .moderate
        default: .irregular
        }
    }

    /// `nil` com menos de 5 noites nos 14 dias que terminam em `day`.
    public init?(nights: [SleepSession], endingAt day: LocalDay) {
        let window = DayRange(endingAt: day, count: Self.windowDays)
        let recent = nights.filter { !$0.isNap && window.contains($0.day) }
        let starts = recent.map { Double($0.startMinute) }
        let ends = recent.map { Double($0.endMinute) }
        guard recent.count >= Self.minimumNights,
            let bedtimeDeviation = Statistics.standardDeviation(starts),
            let wakeDeviation = Statistics.standardDeviation(ends),
            let averageStart = Statistics.mean(starts), let averageEnd = Statistics.mean(ends)
        else { return nil }
        nightCount = recent.count
        self.bedtimeDeviation = bedtimeDeviation
        self.wakeDeviation = wakeDeviation
        averageStartMinute = averageStart
        averageEndMinute = averageEnd
    }
}

/// Frequência cardíaca de repouso, calculada pelo app. A pulseira não envia este valor.
public struct RestingHeartRate: Hashable, Sendable {
    public enum Basis: String, Hashable, Sendable {
        case sleep
        /// Sem sono registrado: medições entre 0h e 6h.
        case earlyMorning

        public var label: String {
            switch self {
            case .sleep: "Durante o sono"
            case .earlyMorning: "Entre 0h e 6h"
            }
        }
    }

    public static let minimumSamples = 6

    public let day: LocalDay
    public let value: Double
    public let basis: Basis
    public let sampleCount: Int

    /// Percentil 10 das medições do sono. Usa o percentil, e não o mínimo, para que uma única
    /// leitura ruim não defina o resultado.
    public init?(day: LocalDay, points: [MetricPoint], night: SleepSession?) {
        let asleep =
            night.map { night in
                points.filter { $0.start >= night.start && $0.start < night.end }.map(\.value)
            } ?? []
        if asleep.count >= Self.minimumSamples {
            value = Statistics.percentile(asleep, 0.1)!
            basis = .sleep
            sampleCount = asleep.count
        } else {
            let early = points.filter { $0.day == day && $0.minuteOfDay < 360 }.map(\.value)
            guard early.count >= Self.minimumSamples else { return nil }
            value = Statistics.percentile(early, 0.1)!
            basis = .earlyMorning
            sampleCount = early.count
        }
        self.day = day
    }

    /// Um valor por dia, para as tendências. `points` deve incluir a véspera do primeiro dia,
    /// porque a noite costuma começar antes da meia-noite.
    public static func series(
        points: [MetricPoint], nights: [SleepSession], in range: DayRange
    ) -> [RestingHeartRate] {
        let byDay = Dictionary(grouping: points, by: \.day)
        let nightByDay = Dictionary(nights.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        return range.days.compactMap { day in
            let relevant = (byDay[day.adding(days: -1)] ?? []) + (byDay[day] ?? [])
            return RestingHeartRate(day: day, points: relevant, night: nightByDay[day])
        }
    }
}

/// HRV média durante o sono, a condição mais comparável de um dia para o outro.
public enum NightlyHRV {
    public static let minimumSamples = 3

    public static func value(points: [MetricPoint], night: SleepSession) -> Double? {
        let values = points.filter { $0.start >= night.start && $0.start < night.end }.map(\.value)
        return values.count >= minimumSamples ? Statistics.mean(values) : nil
    }

    public static func series(points: [MetricPoint], nights: [SleepSession]) -> [DayPoint] {
        let byDay = Dictionary(grouping: points, by: \.day)
        return nights.compactMap { night in
            let relevant = (byDay[night.day.adding(days: -1)] ?? []) + (byDay[night.day] ?? [])
            return value(points: relevant, night: night).map { DayPoint(day: night.day, value: $0) }
        }
    }
}
