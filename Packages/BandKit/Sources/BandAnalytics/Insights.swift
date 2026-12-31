import BandCore
import Foundation

/// Observação curta, gerada no aparelho por regra estatística documentada.
public struct Insight: Hashable, Sendable, Identifiable {
    public enum Topic: String, Hashable, Sendable { case sleep, heart, activity, band }

    public let id: String
    public let topic: Topic
    public let title: String
    public let detail: String
    /// Como a conclusão foi obtida. Sempre visível para a pessoa.
    public let method: String

    public init(id: String, topic: Topic, title: String, detail: String, method: String) {
        self.id = id
        self.topic = topic
        self.title = title
        self.detail = detail
        self.method = method
    }
}

public struct InsightContext: Sendable {
    public var today: LocalDay
    public var sleepMinutes: [DayPoint]
    public var restingHeartRate: [DayPoint]
    public var steps: [DayPoint]
    public var stepGoal: Int

    public init(
        today: LocalDay, sleepMinutes: [DayPoint], restingHeartRate: [DayPoint], steps: [DayPoint],
        stepGoal: Int
    ) {
        self.today = today
        self.sleepMinutes = sleepMinutes
        self.restingHeartRate = restingHeartRate
        self.steps = steps
        self.stepGoal = stepGoal
    }
}

/// Uma regra local. Um futuro serviço de IA seria mais uma implementação, opcional e com
/// consentimento, e nunca substituiria estas.
public protocol InsightRule: Sendable {
    func evaluate(_ context: InsightContext) -> Insight?
}

public struct InsightEngine: Sendable {
    private let rules: [any InsightRule]

    public init(rules: [any InsightRule] = InsightEngine.standardRules) { self.rules = rules }

    public static let standardRules: [any InsightRule] = [
        LastNightRule(), RestingHeartRateRule(), StepStreakRule(), WeeklyStepsRule(), MissingNightsRule(),
    ]

    public func insights(for context: InsightContext) -> [Insight] {
        rules.compactMap { $0.evaluate(context) }
    }
}

/// Última noite bem mais curta ou mais longa que o habitual.
struct LastNightRule: InsightRule {
    func evaluate(_ context: InsightContext) -> Insight? {
        guard let last = context.sleepMinutes.first(where: { $0.day == context.today })?.average,
            let baseline = PersonalBaseline(.sleepDuration, history: context.sleepMinutes, before: context.today)
        else { return nil }
        let difference = last - baseline.center
        guard abs(difference) >= 45, !baseline.typicalRange.contains(last) else { return nil }
        return Insight(
            id: "last-night", topic: .sleep,
            title: difference < 0 ? "Noite mais curta que o habitual" : "Noite mais longa que o habitual",
            detail:
                "Você dormiu \(DurationText.minutes(abs(difference))) a \(difference < 0 ? "menos" : "mais") que a sua mediana.",
            method: "Mediana das últimas \(baseline.dayCount) noites registradas.")
    }
}

/// FC de repouso fora da faixa habitual.
struct RestingHeartRateRule: InsightRule {
    func evaluate(_ context: InsightContext) -> Insight? {
        guard let last = context.restingHeartRate.first(where: { $0.day == context.today })?.average,
            let baseline = PersonalBaseline(
                .restingHeartRate, history: context.restingHeartRate, before: context.today),
            !baseline.typicalRange.contains(last)
        else { return nil }
        let difference = Int((last - baseline.center).rounded())
        return Insight(
            id: "resting-heart-rate", topic: .heart,
            title: difference > 0 ? "FC de repouso acima do habitual" : "FC de repouso abaixo do habitual",
            detail:
                "\(Int(last.rounded())) bpm, \(abs(difference)) bpm \(difference > 0 ? "acima" : "abaixo") da sua mediana.",
            method: "Percentil 10 das medições do sono, comparado com \(baseline.dayCount) dias anteriores.")
    }
}

/// Sequência de dias completos com a meta de passos cumprida.
struct StepStreakRule: InsightRule {
    func evaluate(_ context: InsightContext) -> Insight? {
        guard context.stepGoal > 0 else { return nil }
        let byDay = Dictionary(context.steps.map { ($0.day, $0.average) }, uniquingKeysWith: max)
        let reached = { (day: LocalDay) in (byDay[day] ?? 0) >= Double(context.stepGoal) }
        // Hoje só conta se a meta já foi cumprida; o dia ainda não acabou.
        var day = reached(context.today) ? context.today : context.today.adding(days: -1)
        var count = 0
        while reached(day) {
            count += 1
            day = day.adding(days: -1)
        }
        guard count >= 3 else { return nil }
        return Insight(
            id: "step-streak", topic: .activity, title: "\(count) dias seguidos na meta de passos",
            detail: "Meta atual: \(DurationText.grouped(context.stepGoal)) passos por dia.",
            method: "Dias consecutivos com total de passos igual ou acima da meta.")
    }
}

/// Média de passos dos últimos 7 dias completos contra os 7 anteriores.
struct WeeklyStepsRule: InsightRule {
    func evaluate(_ context: InsightContext) -> Insight? {
        let current = DayRange(endingAt: context.today.adding(days: -1), count: 7)
        let values = { (range: DayRange) in
            context.steps.filter { range.contains($0.day) }.map(\.average)
        }
        guard
            let comparison = PeriodComparison(
                current: values(current), previous: values(current.previous), periodDays: 7, tolerance: 0.15),
            comparison.direction != .stable, let relative = comparison.relativeDifference
        else { return nil }
        let percent = Int((abs(relative) * 100).rounded())
        return Insight(
            id: "weekly-steps", topic: .activity,
            title: relative > 0 ? "Semana mais ativa" : "Semana menos ativa",
            detail:
                "Média de \(DurationText.grouped(Int(comparison.current.rounded()))) passos por dia, \(percent)% \(relative > 0 ? "acima" : "abaixo") da semana anterior.",
            method: "Últimos 7 dias completos contra os 7 anteriores.")
    }
}

/// Noites sem registro costumam ser pulseira fora do pulso ou sem bateria.
struct MissingNightsRule: InsightRule {
    func evaluate(_ context: InsightContext) -> Insight? {
        guard let last = context.sleepMinutes.map(\.day).max() else { return nil }
        let missing = last.days(until: context.today)
        guard missing >= 2 else { return nil }
        return Insight(
            id: "missing-nights", topic: .band, title: "\(missing) noites sem registro de sono",
            detail: "Confira se a pulseira está carregada e bem ajustada ao pulso ao dormir.",
            method: "Dias desde a última noite registrada.")
    }
}

/// Textos numéricos em português, sem depender do idioma do aparelho.
public enum DurationText {
    /// `434` → "7h 14min"; `45` → "45min".
    public static func minutes(_ value: Double) -> String {
        let total = Int(value.rounded())
        let hours = total / 60
        let minutes = total % 60
        if hours == 0 { return "\(minutes)min" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)min"
    }

    /// `12345` → "12.345".
    public static func grouped(_ value: Int) -> String {
        var digits = String(abs(value))
        var groups: [String] = []
        while digits.count > 3 {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits.removeLast(3)
        }
        groups.insert(digits, at: 0)
        return (value < 0 ? "-" : "") + groups.joined(separator: ".")
    }
}
