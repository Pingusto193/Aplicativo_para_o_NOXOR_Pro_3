import BandCore
import Foundation
import Testing

@testable import BandAnalytics

let utc = TimeZone(identifier: "UTC")!
let today = LocalDay(year: 2026, month: 12, day: 30)!

func history(_ values: [Double], endingAt last: LocalDay = today.adding(days: -1)) -> [DayPoint] {
    values.enumerated().map { DayPoint(day: last.adding(days: $0 - values.count + 1), value: $1) }
}

func night(_ day: LocalDay, start: Int, minutes: Int) -> SleepSession {
    let begin = day.date(minutesFromMidnight: start, in: utc)
    return SleepSession(
        day: day, start: begin, end: begin.addingTimeInterval(TimeInterval(minutes * 60)),
        segments: [SleepSegment(stage: .light, start: begin, minutes: minutes)], utcOffset: 0,
        origin: .deviceHistory)
}

func point(_ day: LocalDay, minute: Int, _ value: Double) -> MetricPoint {
    MetricPoint(day: day, minuteOfDay: minute, start: day.date(minutesFromMidnight: minute, in: utc), value: value)
}

@Suite("Estatística básica")
struct StatisticsTests {
    @Test("Valores conhecidos")
    func known() {
        #expect(Statistics.mean([1, 2, 3, 4]) == 2.5)
        #expect(Statistics.median([9, 1, 5]) == 5)
        #expect(Statistics.percentile([10, 20, 30, 40, 50], 0.1) == 14)
        #expect(abs(Statistics.standardDeviation([2, 4, 4, 4, 5, 5, 7, 9])! - 2.138) < 0.001)
        #expect(Statistics.robustDeviation([1, 1, 2, 2, 4, 6, 9]) == 1.4826)
    }

    @Test("Sem dados, sem resultado")
    func empty() {
        #expect(Statistics.mean([]) == nil)
        #expect(Statistics.median([]) == nil)
        #expect(Statistics.standardDeviation([5]) == nil)
        #expect(Statistics.robustDeviation([]) == nil)
    }
}

@Suite("Séries e comparações")
struct SeriesTests {
    @Test("Semanas começam na segunda e são cortadas no limite do gráfico")
    func weeks() {
        // 30/12/2026 é quarta-feira.
        let range = DayRange(endingAt: today, count: 10)
        let points = range.days.map { DayPoint(day: $0, value: Double($0.day)) }
        let buckets = DaySeries.buckets(points, size: .week, in: range)
        #expect(buckets.map(\.range.first.isoString) == ["2026-12-21", "2026-12-28"])
        #expect(buckets.map(\.dayCount) == [7, 3])
        #expect(buckets[0].average == 24)
        #expect(buckets[1].range.last == today)
    }

    @Test("Semana pela metade ocupa no gráfico o espaço de uma inteira")
    func slots() {
        // Começa num domingo: a primeira semana tem um dia só.
        let range = DayRange(first: LocalDay(year: 2026, month: 12, day: 20)!, last: today)
        let buckets = DaySeries.buckets(
            range.days.map { DayPoint(day: $0, value: 1) }, size: .week, in: range)
        #expect(buckets.map(\.dayCount) == [1, 7, 3])
        #expect(buckets.map(\.slot.count) == [7, 7, 7])
        #expect(buckets.map(\.slot.first.isoString) == ["2026-12-14", "2026-12-21", "2026-12-28"])

        let frame = range.extended(to: .week)
        #expect(frame.first == buckets.first?.slot.first && frame.last == buckets.last?.slot.last)
        #expect(range.extended(to: .day) == range)
        #expect(range.extended(to: .month).first.isoString == "2026-12-01")
    }

    @Test("Mês de dezembro termina no dia 31, e fevereiro respeita o calendário")
    func months() {
        #expect(DaySeries.period(containing: today, size: .month).last.isoString == "2026-12-31")
        let february = LocalDay(year: 2028, month: 2, day: 10)!
        #expect(DaySeries.period(containing: february, size: .month).last.isoString == "2028-02-29")
    }

    @Test("Dias sem dado não viram zero nem criam ponto")
    func gaps() {
        let range = DayRange(endingAt: today, count: 21)
        let points = [DayPoint(day: today, value: 10), DayPoint(day: today.adding(days: -20), value: 30)]
        let buckets = DaySeries.buckets(points, size: .week, in: range)
        #expect(buckets.map(\.average) == [30, 10])
    }

    @Test("Comparação exige dados suficientes nos dois períodos")
    func comparison() {
        #expect(PeriodComparison(current: [1, 1], previous: [1, 1, 1], periodDays: 7) == nil)
        let up = PeriodComparison(current: [110, 110, 110], previous: [100, 100, 100], periodDays: 7)
        #expect(up?.direction == .up)
        #expect(up?.relativeDifference == 0.1)
        let stable = PeriodComparison(current: [102, 102, 102], previous: [100, 100, 100], periodDays: 7)
        #expect(stable?.direction == .stable)
        #expect(PeriodComparison(current: [5], previous: [0], periodDays: 1)?.relativeDifference == nil)
    }
}

@Suite("Sono e repouso")
struct SleepAnalysisTests {
    @Test("Regularidade precisa de 5 noites e ignora as antigas")
    func regularity() {
        let regular = (0..<6).map { night(today.adding(days: -$0), start: -30, minutes: 450) }
        let result = SleepRegularity(nights: regular, endingAt: today)
        #expect(result?.deviation == 0)
        #expect(result?.rating == .steady)
        #expect(result?.averageStartMinute == -30)
        #expect(SleepRegularity(nights: Array(regular.prefix(4)), endingAt: today) == nil)
        let old = (20..<30).map { night(today.adding(days: -$0), start: -30, minutes: 450) }
        #expect(SleepRegularity(nights: old, endingAt: today) == nil)
    }

    @Test("Dormir às 23h50 e à 0h10 é regular: a meia-noite não quebra a conta")
    func aroundMidnight() {
        let nights = (0..<8).map { night(today.adding(days: -$0), start: $0.isMultiple(of: 2) ? -10 : 10, minutes: 440) }
        let result = SleepRegularity(nights: nights, endingAt: today)
        #expect((result?.deviation ?? 99) < 11)
    }

    @Test("FC de repouso usa o sono, inclusive a parte antes da meia-noite")
    func restingDuringSleep() {
        let yesterday = today.adding(days: -1)
        let points =
            [point(yesterday, minute: 1_200, 90)]
            + (0..<10).map { point(yesterday, minute: 1_420 + $0, 50) }
            + (0..<10).map { point(today, minute: $0 * 10, 60) } + [point(today, minute: 600, 40)]
        let result = RestingHeartRate(day: today, points: points, night: night(today, start: -30, minutes: 420))
        #expect(result?.value == 50)
        #expect(result?.basis == .sleep)
        #expect(result?.sampleCount == 20)
    }

    @Test("Sem sono registrado usa a madrugada; com poucas medições não inventa valor")
    func restingFallback() {
        let points = (0..<6).map { point(today, minute: $0 * 30, 55) } + [point(today, minute: 700, 45)]
        #expect(RestingHeartRate(day: today, points: points, night: nil)?.basis == .earlyMorning)
        #expect(RestingHeartRate(day: today, points: Array(points.dropFirst(2)), night: nil) == nil)
    }
}

@Suite("Recuperação")
struct RecoveryTests {
    let model = BaselineRecoveryModel()

    @Test("Com menos de 14 dias, continua aprendendo")
    func learning() {
        let input = RecoveryInput(
            day: today, history: [.restingHeartRate: history([Double](repeating: 55, count: 9))])
        #expect(model.assess(input) == .learning(daysCollected: 9, daysRequired: 14))
        #expect(model.assess(RecoveryInput(day: today, history: [:])) == .learning(daysCollected: 0, daysRequired: 14))
    }

    @Test("Histórico suficiente, mas sem a última noite")
    func missingNight() {
        let input = RecoveryInput(
            day: today, history: [.sleepDuration: history([Double](repeating: 440, count: 20))])
        #expect(model.assess(input) == .missingLastNight)
    }

    @Test("Compara cada sinal com o habitual da própria pessoa, sem criar uma nota")
    func standings() throws {
        let hrv = history((0..<20).map { 50 + Double($0 % 3) }) + [DayPoint(day: today, value: 30)]
        let heart = history((0..<20).map { 55 + Double($0 % 2) }) + [DayPoint(day: today, value: 56)]
        guard case .standings(let standings) = model.assess(
            RecoveryInput(day: today, history: [.heartRateVariability: hrv, .restingHeartRate: heart]))
        else {
            Issue.record("esperava comparação de sinais")
            return
        }
        #expect(standings.map(\.signal) == [.heartRateVariability, .restingHeartRate])
        #expect(standings.map(\.position) == [.below, .typical])
    }

    @Test("A última noite não entra na própria base de comparação, e um dia atípico não a distorce")
    func baseline() {
        var values = [Double](repeating: 50, count: 20)
        values[4] = 500
        let points = history(values) + [DayPoint(day: today, value: 900)]
        let baseline = PersonalBaseline(.heartRateVariability, history: points, before: today)
        #expect(baseline?.center == 50)
        #expect(baseline?.typicalRange == 46...54)
        #expect(baseline?.dayCount == 20)
    }
}

@Suite("Destaques")
struct InsightTests {
    func context(
        sleep: [DayPoint] = [], resting: [DayPoint] = [], steps: [DayPoint] = []
    ) -> InsightContext {
        InsightContext(
            today: today, sleepMinutes: sleep, restingHeartRate: resting, steps: steps, stepGoal: 8_000)
    }

    @Test("Noite curta gera destaque com o método explicado")
    func shortNight() throws {
        let sleep = history((0..<20).map { 440 + Double($0 % 5) }) + [DayPoint(day: today, value: 300)]
        let insight = try #require(LastNightRule().evaluate(context(sleep: sleep)))
        #expect(insight.detail == "Você dormiu 2h 22min a menos que a sua mediana.")
        #expect(insight.method.contains("20 noites"))
    }

    @Test("Diferença pequena não vira destaque")
    func normalNight() {
        let sleep = history((0..<20).map { 440 + Double($0 % 5) }) + [DayPoint(day: today, value: 420)]
        #expect(LastNightRule().evaluate(context(sleep: sleep)) == nil)
    }

    @Test("Sequência conta hoje só se a meta já foi cumprida")
    func streak() {
        let steps = history([9_000, 8_000, 8_500]) + [DayPoint(day: today, value: 1_000)]
        #expect(StepStreakRule().evaluate(context(steps: steps))?.title == "3 dias seguidos na meta de passos")
        #expect(StepStreakRule().evaluate(context(steps: history([9_000, 100, 8_500]))) == nil)
    }

    @Test("Noites sem registro geram um lembrete, sem alarme")
    func missingNights() {
        let sleep = [DayPoint(day: today.adding(days: -3), value: 400)]
        #expect(MissingNightsRule().evaluate(context(sleep: sleep))?.title == "3 noites sem registro de sono")
        #expect(MissingNightsRule().evaluate(context()) == nil)
    }

    @Test("Sem dados, nenhum destaque")
    func empty() { #expect(InsightEngine().insights(for: context()).isEmpty) }

    @Test("Textos numéricos em português")
    func texts() {
        #expect(DurationText.minutes(434) == "7h 14min")
        #expect(DurationText.minutes(45) == "45min")
        #expect(DurationText.minutes(480) == "8h")
        #expect(DurationText.grouped(12_345) == "12.345")
        #expect(DurationText.grouped(1_000_007) == "1.000.007")
        #expect(DurationText.grouped(-950) == "-950")
    }
}
