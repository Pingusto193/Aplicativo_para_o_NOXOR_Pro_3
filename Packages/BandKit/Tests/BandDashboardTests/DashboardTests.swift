import BandAnalytics
import BandCore
import BandDemo
import BandPersistence
import Foundation
import Testing

@testable import BandDashboard

private let zone = TimeZone(identifier: "America/Sao_Paulo")!
private let today = LocalDay(year: 2026, month: 12, day: 30)!
private let now = today.date(minutesFromMidnight: 21 * 60 + 30, in: zone)

/// Bancos demonstrativos que os testes só leem. Cada cenário é gerado uma vez: o de histórico extenso tem
/// 400 dias, e refazê-lo em cada caso tomaria o processador dos outros testes.
private actor DemoStores {
    static let shared = DemoStores()
    private var stores: [DemoScenario: Task<HealthStore, any Error>] = [:]

    func store(_ scenario: DemoScenario) async throws -> HealthStore {
        if let ready = stores[scenario] { return try await ready.value }
        let task = Task {
            let store = try HealthStore(inMemory: .demo)
            let data = DemoGenerator(scenario: scenario, now: now, timeZone: zone).generate()
            try await store.save(data.samples)
            try await store.save(data.activity)
            try await store.save(data.sleep)
            return store
        }
        stores[scenario] = task
        return try await task.value
    }
}

@Suite("Conteúdo das telas")
struct DashboardTests {
    func builder(_ scenario: DemoScenario) async throws -> DashboardBuilder {
        DashboardBuilder(store: try await DemoStores.shared.store(scenario))
    }

    @Test("Hoje reúne todos os indicadores")
    func today() async throws {
        let snapshot = try await builder(.typicalDay).today(Self.day, goals: Goals())
        #expect(!snapshot.isEmpty)
        #expect(snapshot.night?.day == Self.day)
        #expect(snapshot.previousNight == nil)
        #expect(snapshot.latestHeartRate != nil)
        #expect(snapshot.restingHeartRate?.basis == .sleep)
        #expect(snapshot.hrvWeek.count == 7)
        #expect(snapshot.hourlySteps.count == 24)
        #expect(snapshot.hourlySteps.reduce(0, +) == snapshot.activity?.steps)
        guard case .standings(let standings) = snapshot.recovery else {
            Issue.record("esperava comparação de sinais")
            return
        }
        #expect(standings.count == 3)
    }

    static let day = LocalDay(year: 2026, month: 12, day: 30)!

    @Test("Valor implausível fica no banco, mas não chega às telas")
    func implausibleValues() async throws {
        let store = try HealthStore(inMemory: .real)
        func sample(_ metric: MetricKind, minute: Int, _ value: Double) -> MetricSample {
            MetricSample(
                metric: metric, start: Self.day.date(minutesFromMidnight: minute, in: zone), value: value,
                timeZone: zone, origin: .deviceHistory)
        }
        try await store.save([
            sample(.heartRate, minute: 600, 64), sample(.heartRate, minute: 605, 251),
            sample(.oxygenSaturation, minute: 120, 97), sample(.oxygenSaturation, minute: 180, 12),
        ])
        let dashboard = DashboardBuilder(store: store)
        let snapshot = try await dashboard.today(Self.day, goals: Goals())
        #expect(snapshot.latestHeartRate?.value == 64)
        #expect(snapshot.oxygen.map(\.value) == [97])
        #expect(try await dashboard.metric(.heartRate, period: .today, endingAt: Self.day).samples.count == 1)
        #expect(try await store.samples(.heartRate, in: DayRange(first: Self.day, last: Self.day)).count == 2)
    }

    @Test("Sono ruim aparece nos sinais e nos destaques")
    func poorSleep() async throws {
        let snapshot = try await builder(.poorSleep).today(Self.day, goals: Goals())
        guard case .standings(let standings) = snapshot.recovery else {
            Issue.record("esperava comparação de sinais")
            return
        }
        let positions = Dictionary(uniqueKeysWithValues: standings.map { ($0.signal, $0.position) })
        #expect(positions[.sleepDuration] == .below)
        #expect(positions[.heartRateVariability] == .below)
        #expect(positions[.restingHeartRate] == .above)
        #expect(snapshot.insights.contains { $0.id == "last-night" })
    }

    @Test("Sem dados, a tela sabe que está vazia e a recuperação está aprendendo")
    func empty() async throws {
        let snapshot = try await builder(.noData).today(Self.day, goals: Goals())
        #expect(snapshot.isEmpty)
        #expect(snapshot.recovery == .learning(daysCollected: 0, daysRequired: 14))
        #expect(snapshot.insights.isEmpty)
        let history = try await builder(.noData).metric(.heartRate, period: .week, endingAt: Self.day)
        #expect(history.isEmpty && history.average == nil && history.comparison == nil)
    }

    @Test("Pulseira desconectada: mostra a última noite conhecida sem fingir que é de hoje")
    func disconnected() async throws {
        let snapshot = try await builder(.bandDisconnected).today(Self.day, goals: Goals())
        #expect(snapshot.night == nil)
        #expect(snapshot.previousNight?.day == Self.day.adding(days: -1))
        #expect(snapshot.activity == nil)
        #expect(snapshot.recovery == .missingLastNight)
    }

    @Test("Históricos em todos os períodos", arguments: MetricKind.allCases, HistoryPeriod.allCases)
    func metric(_ metric: MetricKind, _ period: HistoryPeriod) async throws {
        let history = try await builder(.longHistory).metric(metric, period: period, endingAt: Self.day)
        #expect(history.daysWithData == history.range.count)
        let average = try #require(history.average)
        let (minimum, maximum) = (try #require(history.minimum), try #require(history.maximum))
        #expect(minimum <= average && average <= maximum)
        #expect(history.samples.isEmpty == (period != .today))
        // Há 400 dias de dados: só o ano não tem período anterior completo.
        #expect((history.comparison == nil) == (period == .year))
        #expect(history.buckets.count <= 31)
        #expect((history.restingAverage != nil) == (metric == .heartRate))
    }

    @Test("Dia em andamento não puxa a média da semana")
    func todayIsExcludedFromAverages() async throws {
        let builder = try await builder(.typicalDay)
        let history = try await builder.activity(period: .week, endingAt: Self.day, goals: Goals())
        let earlier = history.days.filter { $0.day < Self.day }.map { Double($0.steps) }
        #expect(history.averageSteps == Statistics.mean(earlier))
        #expect(history.days.count == 7)
        #expect(try await builder.activity(period: .today, endingAt: Self.day, goals: Goals()).comparison == nil)

        // Compara com os 7 dias logo antes dos que estão na tela, sem pular nenhum.
        let before = try await builder.activity(
            period: .week, endingAt: history.range.first.adding(days: -1), goals: Goals())
        #expect(history.comparison?.previous == Statistics.mean(before.days.map { Double($0.steps) }))
    }

    @Test("Detalhe da noite traz o que foi medido durante o sono")
    func night() async throws {
        let builder = try await builder(.typicalDay)
        let detail = try #require(try await builder.night(on: Self.day))
        #expect(detail.heartRate.allSatisfy { $0.start >= detail.session.start && $0.start < detail.session.end })
        #expect(detail.heartRate.count > 60)
        #expect(detail.hrv != nil && detail.minimumOxygen != nil && detail.usualMinutes != nil)
        #expect(try await builder.night(on: Self.day.adding(days: 3)) == nil)
    }

    @Test("Histórico de sono com regularidade e comparação")
    func sleep() async throws {
        let history = try await builder(.longHistory).sleep(period: .month, endingAt: Self.day)
        #expect(history.nights.count == 30)
        #expect(history.regularity?.nightCount == 14)
        #expect(history.regularityNights.count == 14)
        #expect(history.comparison != nil)
        let stages = history.averageStageMinutes
        let asleep = (stages[.light] ?? 0) + (stages[.deep] ?? 0) + (stages[.rem] ?? 0)
        #expect(abs(asleep - (history.averageMinutes ?? 0)) < 0.001)
    }

    @Test("Um ano de histórico é calculado em tempo de tela")
    func performance() async throws {
        let builder = try await builder(.longHistory)
        let clock = ContinuousClock()
        let duration = try await clock.measure {
            _ = try await builder.metric(.heartRate, period: .year, endingAt: Self.day)
        }
        #expect(duration < .seconds(2), "\(duration)")
    }
}
