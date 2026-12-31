import BandAnalytics
import BandCore
@testable import BandDashboard
import Foundation
import Testing

private let zone = TimeZone(identifier: "America/Sao_Paulo")!
private func day(_ text: String) -> LocalDay { LocalDay(isoString: text)! }

@Suite("Textos em português")
struct DisplayTextTests {
    @Test("Datas")
    func dates() {
        let wednesday = day("2026-12-30")
        #expect(DateText.full(wednesday) == "quarta-feira, 30 de dezembro")
        #expect(DateText.short(wednesday) == "30 de dez.")
        #expect(DateText.weekdayInitial(wednesday) == "Q")
        #expect(DateText.relative(wednesday, today: wednesday) == "Hoje")
        #expect(DateText.relative(wednesday, today: day("2026-12-31")) == "Ontem")
        #expect(DateText.relative(day("2026-12-28"), today: wednesday) == "seg., 28 de dez.")
        #expect(DateText.relative(day("2025-12-28"), today: wednesday) == "dom., 28 de dez. de 2025")
    }

    @Test("Períodos de um ponto do gráfico")
    func ranges() {
        func text(_ first: String, _ last: String) -> String {
            DateText.range(DayRange(first: day(first), last: day(last)))
        }
        #expect(text("2026-12-30", "2026-12-30") == "qua., 30 de dez.")
        #expect(text("2026-12-21", "2026-12-27") == "21 a 27 de dez.")
        #expect(text("2026-11-30", "2026-12-06") == "30 de nov. a 6 de dez.")
        #expect(text("2026-02-01", "2026-02-28") == "fevereiro de 2026")
        #expect(text("2026-12-01", "2026-12-30") == "1 a 30 de dez.")
    }

    @Test("Relógio, inclusive antes da meia-noite")
    func clock() {
        #expect(DateText.clock(0) == "00:00")
        #expect(DateText.clock(408) == "06:48")
        #expect(DateText.clock(-48) == "23:12")
        #expect(DateText.clock(1_440) == "00:00")
    }

    @Test("Tempo decorrido")
    func elapsed() {
        let now = day("2026-12-30").date(minutesFromMidnight: 14 * 60, in: zone)
        func text(_ minutes: Double) -> String {
            DateText.elapsed(since: now.addingTimeInterval(-minutes * 60), now: now, in: zone)
        }
        #expect(text(0.3) == "agora")
        #expect(text(-5) == "agora")
        #expect(text(12) == "há 12 min")
        #expect(text(185) == "há 3 h")
        #expect(text(16 * 60) == "ontem, 22:00")
        #expect(text(3 * 1_440) == "27 de dez.")
    }

    @Test("Saudação", arguments: [(4, "Boa noite"), (5, "Bom dia"), (12, "Boa tarde"), (18, "Boa noite")])
    func greeting(_ hour: Int, _ expected: String) {
        let date = day("2026-12-30").date(minutesFromMidnight: hour * 60, in: zone)
        #expect(DateText.greeting(at: date, in: zone) == expected)
    }

    @Test("Números e distâncias")
    func numbers() {
        #expect(NumberText.decimal(4.86) == "4,9")
        #expect(NumberText.decimal(12.04) == "12,0")
        #expect(NumberText.decimal(-0.5) == "−0,5")
        #expect(NumberText.decimal(-0.01) == "0,0")
        #expect(NumberText.decimal(1_234.5, digits: 0) == "1.235")
        #expect(NumberText.decimal(0.05, digits: 2) == "0,05")
        #expect(NumberText.grouped(12_345) == "12.345")
        #expect([0, 500, 1_000, 2_500, 15_000].map { NumberText.compact($0) } == ["0", "500", "1 mil", "2,5 mil", "15 mil"])
        #expect(NumberText.signed(4) == "+4")
        #expect(NumberText.signed(-1_200) == "−1.200")
        #expect(NumberText.distance(5_630, unit: .kilometers) == "5,6")
        #expect(NumberText.distance(5_630, unit: .miles) == "3,5")
    }
}

@Suite("Mostrador de 24 horas")
struct DayTimelineTests {
    let today = day("2026-12-30")

    func beat(_ minute: Int, _ value: Double) -> MetricSample {
        MetricSample(
            metric: .heartRate, start: today.date(minutesFromMidnight: minute, in: zone), value: value,
            timeZone: zone, origin: .demo)
    }

    func night(from start: Int, _ blocks: [(SleepStage, Int)]) -> SleepSession {
        var cursor = today.date(minutesFromMidnight: start, in: zone)
        let segments = blocks.map { stage, minutes in
            defer { cursor = cursor.addingTimeInterval(Double(minutes) * 60) }
            return SleepSegment(stage: stage, start: cursor, minutes: minutes)
        }
        return SleepSession(
            day: today, start: segments[0].start, end: cursor, segments: segments, utcOffset: -10_800,
            origin: .demo)
    }

    @Test("O sono vira arcos contínuos, abertos onde houve vigília")
    func sleepArcs() {
        let session = night(from: -48, [(.light, 60), (.deep, 40), (.awake, 10), (.rem, 30)])
        let timeline = DayTimeline(night: session, heartRate: [], hourlySteps: [])
        #expect(timeline.sleepArcs == [.init(start: -48, end: 52), .init(start: 62, end: 92)])
        #expect(timeline.reading(at: 1_439 - 10).stage == .light)  // 23:49 da véspera
        #expect(timeline.reading(at: 20).stage == .deep)
        #expect(timeline.reading(at: 55).stage == .awake)
        #expect(timeline.reading(at: 92).stage == nil)
        #expect(timeline.reading(at: 1_380).stage == nil)
    }

    @Test("A linha de batimentos se interrompe onde falta registro")
    func heartGaps() {
        let timeline = DayTimeline(
            night: nil, heartRate: [beat(0, 60), beat(30, 62), beat(300, 80), beat(305, 82), beat(310, 250)],
            hourlySteps: [Int](repeating: 0, count: 24))
        #expect(timeline.heartSegments.map(\.count) == [2, 2])
        #expect(timeline.heartRange == 56...124)
        #expect(timeline.reading(at: 32).heartRate == 62)
        #expect(timeline.reading(at: 150).heartRate == nil)
    }

    @Test("Passos por hora com escala mínima")
    func steps() {
        var hours = [Int](repeating: 0, count: 24)
        hours[8] = 420
        let timeline = DayTimeline(night: nil, heartRate: [], hourlySteps: hours)
        #expect(timeline.peakSteps == 1_000)
        #expect(timeline.reading(at: 8 * 60 + 59).steps == 420)
        #expect(!timeline.isEmpty)
        #expect(DayTimeline(night: nil, heartRate: [], hourlySteps: []).isEmpty)
    }
}

@Suite("Eixos dos gráficos")
struct ChartAxisTests {
    let last = day("2026-12-30")

    @Test("Semana mostra os dias; mês, de 7 em 7; ano, meses alternados")
    func labels() {
        let week = AxisTick.ticks(for: DayRange(endingAt: last, count: 7), size: .day)
        #expect(week.map(\.label) == ["qui", "sex", "sáb", "dom", "seg", "ter", "qua"])
        let month = AxisTick.ticks(for: DayRange(endingAt: last, count: 30), size: .day)
        #expect(month.map(\.label) == ["2/12", "9/12", "16/12", "23/12", "30/12"])
        let quarter = AxisTick.ticks(for: DayRange(endingAt: last, count: 90), size: .week)
        #expect(quarter.map(\.label) == ["nov.", "dez."])
        let year = AxisTick.ticks(for: DayRange(endingAt: last, count: 365), size: .month)
        #expect(year.map(\.label) == ["jan.", "mar.", "mai.", "jul.", "set.", "nov."])
        #expect(year.first?.position == Double(day("2026-01-01").daysSinceEpoch))
    }

    @Test("Mês que mal começou não ganha nome: ele sairia pela borda")
    func labelsNearTheEnd() {
        let quarter = AxisTick.ticks(for: DayRange(endingAt: day("2026-12-03"), count: 90), size: .week)
        #expect(quarter.map(\.label) == ["out.", "nov."])
        let later = AxisTick.ticks(for: DayRange(endingAt: day("2026-12-08"), count: 90), size: .week)
        #expect(later.map(\.label) == ["out.", "nov.", "dez."])
    }

    @Test("O toque encontra o ponto mais próximo")
    func nearest() {
        let range = DayRange(endingAt: last, count: 7)
        let buckets = DaySeries.buckets(
            [DayPoint(day: range.first, value: 1), DayPoint(day: last, value: 2)], size: .day, in: range)
        #expect(buckets.nearest(to: Double(range.first.daysSinceEpoch) + 2)?.average == 1)
        #expect(buckets.nearest(to: Double(last.daysSinceEpoch) + 9)?.average == 2)
        #expect([SeriesBucket]().nearest(to: 0) == nil)
    }
}
