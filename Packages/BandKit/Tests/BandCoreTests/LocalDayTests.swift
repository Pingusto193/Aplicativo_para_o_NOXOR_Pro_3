import Foundation
import Testing

@testable import BandCore

@Suite("Dia civil")
struct LocalDayTests {
    let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
    let newYork = TimeZone(identifier: "America/New_York")!

    @Test("Ida e volta entre data civil e dias desde 1970, por mais de um século")
    func roundTrip() {
        for offset in stride(from: -20_000, through: 40_000, by: 13) {
            let day = LocalDay(daysSinceEpoch: offset)
            #expect(day.daysSinceEpoch == offset)
            #expect(LocalDay(key: day.key) == day)
            #expect(LocalDay(isoString: day.isoString) == day)
        }
        #expect(LocalDay(daysSinceEpoch: 0).isoString == "1970-01-01")
    }

    @Test("Rejeita datas inexistentes")
    func invalidDates() {
        #expect(LocalDay(year: 2026, month: 2, day: 29) == nil)
        #expect(LocalDay(year: 2028, month: 2, day: 29) != nil)
        #expect(LocalDay(year: 2026, month: 13, day: 1) == nil)
        #expect(LocalDay(key: 20_260_431) == nil)
        #expect(LocalDay(isoString: "2026-1") == nil)
    }

    @Test("O mesmo instante cai em dias diferentes conforme o fuso")
    func dayDependsOnTimeZone() {
        let instant = Date(timeIntervalSince1970: 1_798_678_800)  // 2026-12-31 01:00 UTC
        #expect(LocalDay(instant, in: TimeZone(secondsFromGMT: 0)!).isoString == "2026-12-31")
        #expect(LocalDay(instant, in: saoPaulo).isoString == "2026-12-30")
    }

    @Test("Minuto do relógio de parede, inclusive no dia em que ele muda")
    func minuteOfDay() {
        let day = LocalDay(year: 2026, month: 3, day: 8)!
        for minute in [0, 1, 90, 210, 1_439] {
            let date = day.date(minutesFromMidnight: minute, in: newYork)
            #expect(LocalDay.minuteOfDay(date, in: newYork) == minute)
        }
        #expect(LocalDay.minuteOfDay(Date(timeIntervalSince1970: -60), in: TimeZone(secondsFromGMT: 0)!) == 1_439)
    }

    @Test("Minutos negativos caem no dia anterior")
    func negativeMinutes() {
        let day = LocalDay(year: 2026, month: 12, day: 31)!
        let start = day.start(in: saoPaulo)
        #expect(day.date(minutesFromMidnight: -30, in: saoPaulo) == start.addingTimeInterval(-1_800))
        #expect(day.date(minutesFromMidnight: 1_440, in: saoPaulo) == day.adding(days: 1).start(in: saoPaulo))
    }

    @Test("Horário de verão: dias de 23 e 25 horas")
    func daylightSaving() {
        let springForward = LocalDay(year: 2026, month: 3, day: 8)!
        let fallBack = LocalDay(year: 2026, month: 11, day: 1)!
        #expect(springForward.interval(in: newYork).duration == 23 * 3_600)
        #expect(fallBack.interval(in: newYork).duration == 25 * 3_600)

        // 02:30 não existe em 8 de março: desloca para 03:30 (EDT).
        let missing = springForward.date(minutesFromMidnight: 150, in: newYork)
        #expect(newYork.secondsFromGMT(for: missing) == -4 * 3_600)
        #expect(missing == springForward.date(minutesFromMidnight: 210, in: newYork))

        // 01:30 ocorre duas vezes em 1º de novembro: vale a primeira (EDT).
        let ambiguous = fallBack.date(minutesFromMidnight: 90, in: newYork)
        #expect(newYork.secondsFromGMT(for: ambiguous) == -4 * 3_600)
    }

    @Test("Dia da semana começa na segunda-feira")
    func weekday() {
        #expect(LocalDay(year: 2026, month: 12, day: 28)!.weekdayIndex == 0)
        #expect(LocalDay(year: 2027, month: 1, day: 3)!.weekdayIndex == 6)
        #expect(LocalDay(year: 1969, month: 12, day: 31)!.weekdayIndex == 2)
    }

    @Test("Intervalos e período anterior")
    func ranges() {
        let last = LocalDay(year: 2026, month: 3, day: 2)!
        let week = DayRange(endingAt: last, count: 7)
        #expect(week.count == 7)
        #expect(week.first.isoString == "2026-02-24")
        #expect(week.previous.last.isoString == "2026-02-23")
        #expect(week.previous.count == 7)
        #expect(week.days.count == 7)
    }

    @Test("Codifica como AAAA-MM-DD")
    func codable() throws {
        let day = LocalDay(year: 2026, month: 1, day: 5)!
        let data = try JSONEncoder().encode([day])
        #expect(String(decoding: data, as: UTF8.self) == "[\"2026-01-05\"]")
        #expect(try JSONDecoder().decode([LocalDay].self, from: data) == [day])
    }
}

@Suite("Sessão de sono")
struct SleepSessionTests {
    @Test("Totais, eficiência, despertares e horários relativos ao dia de acordar")
    func totals() {
        let zone = TimeZone(identifier: "America/Sao_Paulo")!
        let day = LocalDay(year: 2026, month: 6, day: 14)!
        let start = day.date(minutesFromMidnight: -20, in: zone)
        var cursor = start
        var segments: [SleepSegment] = []
        for (stage, minutes) in [
            (SleepStage.awake, 5), (.light, 60), (.deep, 45), (.awake, 3), (.light, 30), (.rem, 40), (.awake, 7),
        ] {
            segments.append(SleepSegment(stage: stage, start: cursor, minutes: minutes))
            cursor = segments.last!.end
        }
        let session = SleepSession(
            day: day, start: start, end: cursor, segments: segments,
            utcOffset: zone.secondsFromGMT(for: start), origin: .demo)

        #expect(session.asleepMinutes == 175)
        #expect(session.inBedMinutes == 190)
        #expect(session.awakenings == 1)
        #expect(session.startMinute == -20)
        #expect(session.endMinute == 170)
        #expect(abs((session.share(of: .deep) ?? 0) - 45.0 / 175.0) < 1e-9)
        #expect(session.share(of: .awake) == nil)
        #expect(abs((session.efficiency ?? 0) - 175.0 / 190.0) < 1e-9)
    }

    @Test("Catálogo: identificadores únicos e nenhum indicador validado sem evidência")
    func catalog() {
        let ids = MetricCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        // Este teste existe para lembrar: só mude para "validado" com resultado real registrado
        // em docs/DEVICE_COMPATIBILITY.md.
        #expect(!MetricCatalog.all.contains { $0.stage == .validatedWithBand })
    }
}
