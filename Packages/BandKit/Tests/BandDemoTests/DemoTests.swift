import BandAnalytics
import BandCore
import Foundation
import Testing

@testable import BandDemo

private let zone = TimeZone(identifier: "America/Sao_Paulo")!
private let today = LocalDay(year: 2026, month: 12, day: 30)!
private let now = today.date(minutesFromMidnight: 21 * 60 + 30, in: zone)

@Suite("Dados demonstrativos")
struct DemoGeneratorTests {
    func dataset(_ scenario: DemoScenario) -> DemoDataset {
        DemoGenerator(scenario: scenario, now: now, timeZone: zone).generate()
    }

    @Test("Tudo leva o rótulo demonstrativo e nada está no futuro", arguments: DemoScenario.allCases)
    func labelled(_ scenario: DemoScenario) {
        let data = dataset(scenario)
        #expect(data.samples.allSatisfy { $0.origin == .demo && $0.start <= now })
        #expect(data.activity.allSatisfy { $0.origin == .demo && $0.start <= now })
        #expect(data.sleep.allSatisfy { $0.origin == .demo && $0.end <= now })
        #expect(data.samples.allSatisfy { $0.quality == .plausible })
    }

    @Test("A mesma situação gera sempre os mesmos números")
    func deterministic() {
        let first = dataset(.typicalDay)
        let second = dataset(.typicalDay)
        #expect(first.samples == second.samples)
        #expect(first.sleep == second.sleep)
    }

    @Test("Noites plausíveis: blocos contínuos, sem acordado no fim", arguments: DemoScenario.allCases)
    func nights(_ scenario: DemoScenario) {
        for night in dataset(scenario).sleep {
            #expect((180...720).contains(night.inBedMinutes))
            #expect(night.segments.reduce(0) { $0 + $1.minutes } == night.inBedMinutes)
            #expect(zip(night.segments, night.segments.dropFirst()).allSatisfy { $0.end == $1.start })
            #expect(night.segments.last?.stage != .awake)
        }
    }

    @Test("Cada cenário mostra o que promete")
    func scenarios() throws {
        let typical = dataset(.typicalDay)
        let poor = dataset(.poorSleep)
        let good = dataset(.goodRecovery)
        let last = { (data: DemoDataset) in data.sleep.last { $0.day == today } }
        let (typicalNight, poorNight, goodNight) = (
            try #require(last(typical)), try #require(last(poor)), try #require(last(good))
        )
        #expect(poorNight.asleepMinutes < 300)
        #expect(goodNight.asleepMinutes > typicalNight.asleepMinutes)
        #expect(poorNight.awakenings > goodNight.awakenings)

        let steps = { (data: DemoDataset, day: LocalDay) in
            data.activity.filter { $0.day == day }.reduce(0) { $0 + $1.steps }
        }
        #expect(steps(dataset(.lowActivity), today) < 2_500)
        #expect(steps(typical, today) > 4_000)

        #expect(dataset(.noData).samples.isEmpty)
        #expect(Set(dataset(.longHistory).samples.map(\.day)).count == 400)
        #expect(dataset(.bandDisconnected).samples.last?.day == today.adding(days: -1))
    }

    @Test("Durante o sono o coração bate mais devagar do que de dia")
    func coherence() throws {
        let data = dataset(.typicalDay)
        let night = try #require(data.sleep.last)
        let heart = data.samples.filter { $0.metric == .heartRate && $0.day == today }
        let asleep = heart.filter { $0.start >= night.start && $0.start < night.end }.map(\.value)
        let awake = heart.filter { $0.start >= night.end }.map(\.value)
        let (asleepMean, awakeMean) = (
            try #require(Statistics.mean(asleep)), try #require(Statistics.mean(awake))
        )
        #expect(asleepMean + 8 < awakeMean)
    }
}

@MainActor
@Suite("Fonte de dados demonstrativa")
struct MockDataProviderTests {
    @Test("Usa banco próprio, só na memória, e o marca como demonstração")
    func separateStore() async throws {
        let provider = try MockDataProvider(scenario: .typicalDay, clock: .fixed(now, zone))
        #expect(provider.isDemo)
        #expect(provider.store.kind == .demo)
        try await provider.prepare()
        try await provider.prepare()
        let statistics = try await provider.store.statistics()
        #expect(statistics.nightCount == 45)
        #expect(statistics.lastDay == today)
        #expect(provider.dataRevision == 1)
        #expect(provider.status.battery?.origin == .demo)
    }

    @Test("Sem dados e desconectada refletem isso no estado")
    func states() throws {
        let empty = try MockDataProvider(scenario: .noData, clock: .fixed(now, zone))
        #expect(empty.status.state == .disconnected(.neverPaired))
        let away = try MockDataProvider(scenario: .bandDisconnected, clock: .fixed(now, zone))
        #expect(away.status.state == .disconnected(.waitingForBand))
        #expect(away.status.battery?.level == 23)
    }
}
