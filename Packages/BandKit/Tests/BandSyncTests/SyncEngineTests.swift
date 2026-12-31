import BandBluetooth
import BandCore
import BandDemo
import BandPersistence
import BandProtocol
import Foundation
import Testing

@testable import BandSync

let zone = TimeZone(identifier: "America/Sao_Paulo")!
let today = LocalDay(year: 2026, month: 12, day: 30)!
let fixedNow = today.date(minutesFromMidnight: 21 * 60 + 30, in: zone)
let fixedClock = BandClock.fixed(fixedNow, zone)
let lastWeek = DayRange(endingAt: today, count: 7)

/// Gerado uma vez só: repetir em cada teste ocuparia o processador e estouraria os prazos curtos dos outros.
private let typicalContent = SimulatedBandContent(
    dataset: DemoGenerator(scenario: .typicalDay, now: fixedNow, timeZone: zone).generate(), today: today)

func demoContent() -> SimulatedBandContent { typicalContent }

@Suite("Planejamento da sincronização")
struct SyncPlannerTests {
    @Test("Pede do mais recente para o mais antigo e pula os dias completos")
    func days() {
        let done: Set<LocalDay> = [today.adding(days: -1), today.adding(days: -3)]
        let days = SyncPlanner.days(today: today, depth: 5, finalDays: done)
        #expect(days == [today, today.adding(days: -2), today.adding(days: -4)])
    }

    @Test("Um dia só é definitivo horas depois de terminar, e se veio inteiro")
    func finality() {
        let yesterday = today.adding(days: -1)
        let justAfterMidnight = today.date(minutesFromMidnight: 30, in: zone)
        let morning = today.date(minutesFromMidnight: 7 * 60, in: zone)
        #expect(!SyncPlanner.isFinal(yesterday, isComplete: true, now: justAfterMidnight, timeZone: zone))
        #expect(SyncPlanner.isFinal(yesterday, isComplete: true, now: morning, timeZone: zone))
        #expect(!SyncPlanner.isFinal(yesterday, isComplete: false, now: morning, timeZone: zone))
        #expect(!SyncPlanner.isFinal(today, isComplete: true, now: morning, timeZone: zone))
    }
}

@Suite("Motor de sincronização")
struct SyncEngineTests {
    struct Setup {
        let band: SimulatedBand
        let session: BandSession
        let store: HealthStore
        let engine: SyncEngine
        var driver: QCBandDriver { QCBandDriver(session: session) }
    }

    func setUp(
        _ faults: SimulatedBandFaults = .init(), store: HealthStore? = nil,
        content: SimulatedBandContent? = nil
    ) async throws -> Setup {
        let band = SimulatedBand(content: content ?? demoContent(), faults: faults)
        let session = BandSession(link: band, timing: .testing, log: BandLog())
        _ = try await session.prepare()
        let store = try store ?? HealthStore(inMemory: .real)
        return Setup(
            band: band, session: session, store: store, engine: SyncEngine(store: store, clock: fixedClock))
    }

    @Test("Primeira sincronização baixa os 7 dias de todas as categorias")
    func firstSync() async throws {
        let setup = try await setUp()
        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.outcome == .succeeded)
        #expect(run.items.map(\.category) == DataCategory.allCases)
        #expect(run.items.allSatisfy { $0.outcome == .updated && $0.records > 0 })

        let store = setup.store
        #expect(try await store.dailySummaries(.heartRate, in: lastWeek).count == 7)
        #expect(try await store.dailySummaries(.oxygenSaturation, in: lastWeek).count == 7)
        #expect(try await store.dailyActivity(in: lastWeek).count == 7)
        #expect(try await store.sleep(in: lastWeek).count == 7)
        #expect(try await store.latestBattery()?.level == 76)
        #expect(try await store.lastSuccessfulSync() == fixedNow)
        #expect(try await store.statistics().syncCount == 1)
    }

    @Test("Segunda sincronização pede só o que falta e não duplica nada")
    func incremental() async throws {
        let setup = try await setUp()
        _ = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        let before = try await setup.store.statistics()
        let firstWrites = setup.band.receivedWrites.count

        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.outcome == .succeeded)
        let after = try await setup.store.statistics()
        #expect(after.sampleCount == before.sampleCount)
        #expect(after.activityCount == before.activityCount)
        #expect(after.nightCount == before.nightCount)
        #expect(run.items.first { $0.category == .heartRate }?.records == 0)

        // Hoje para cada uma das 4 categorias diárias, 2 consultas de formato, totais, bateria e 2 longas.
        let secondWrites = setup.band.receivedWrites.count - firstWrites
        #expect(secondWrites == 10)
        #expect(firstWrites == 34)
    }

    @Test("Valor que mudou na pulseira é atualizado no banco")
    func updatedValue() async throws {
        let setup = try await setUp()
        _ = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        setup.band.update { $0.heartRate[today]?[0] = 99 }
        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.items.first { $0.category == .heartRate }?.records == 1)
        let samples = try await setup.store.samples(.heartRate, in: DayRange(first: today, last: today))
        #expect(samples.first?.value == 99)
    }

    @Test("Categoria sem suporte não impede as outras")
    func isolation() async throws {
        var faults = SimulatedBandFaults()
        faults.unsupportedCommands = [0x39]
        faults.silentCommands = [0x37]
        let setup = try await setUp(faults)
        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.outcome == .partial)
        let outcomes = Dictionary(uniqueKeysWithValues: run.items.map { ($0.category, $0.outcome) })
        #expect(outcomes[.heartRateVariability] == .unsupported)
        #expect(outcomes[.stress] == .failed)
        #expect(outcomes[.sleep] == .updated)
        #expect(run.message?.contains("Estresse") == true)
        #expect(try await setup.store.samples(.stress, in: lastWeek).isEmpty)
    }

    @Test("Só falta de suporte ainda é uma sincronização bem-sucedida")
    func unsupportedOnly() async throws {
        var faults = SimulatedBandFaults()
        faults.structure = .commandChannelOnly
        let setup = try await setUp(faults)
        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.outcome == .succeeded)
        #expect(run.items.filter { $0.outcome == .unsupported }.map(\.category) == [.oxygenSaturation, .sleep])
    }

    @Test("Resposta incompleta é guardada, mas o dia será pedido de novo")
    func incompleteDay() async throws {
        var faults = SimulatedBandFaults()
        faults.droppedPackets = [0x15: [5]]
        let setup = try await setUp(faults)
        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.items.first { $0.category == .heartRate }?.outcome == .partial)
        #expect(try await setup.store.finalDays(for: .heartRate, in: lastWeek).isEmpty)
        #expect(try await setup.store.finalDays(for: .activity, in: lastWeek).count == 6)
        #expect(try await setup.store.samples(.heartRate, in: lastWeek).isEmpty == false)
    }

    @Test("Queda no meio guarda o que já chegou e registra a interrupção")
    func disconnection() async throws {
        var faults = SimulatedBandFaults()
        faults.disconnectAfterWrites = 12
        let setup = try await setUp(faults)
        let run = try await setup.engine.sync(with: setup.driver, trigger: .automatic)
        #expect(run.outcome == .partial)
        #expect(run.items.last?.outcome == .failed)
        #expect(run.items.count < DataCategory.allCases.count)
        #expect(try await setup.store.samples(.heartRate, in: lastWeek).isEmpty == false)

        // Ao reconectar, a próxima sincronização completa o que faltou.
        let again = try await setUp(store: setup.store)
        let second = try await again.engine.sync(with: again.driver, trigger: .automatic)
        #expect(second.outcome == .succeeded)
        #expect(try await setup.store.dailyActivity(in: lastWeek).count == 7)
    }

    @Test("Pulseira recém-zerada: sincroniza sem erro e sem inventar dados")
    func emptyBand() async throws {
        let setup = try await setUp(content: SimulatedBandContent(today: today))
        let run = try await setup.engine.sync(with: setup.driver, trigger: .manual)
        #expect(run.outcome == .succeeded)
        #expect(run.items.first { $0.category == .heartRate }?.outcome == .empty)
        #expect(try await setup.store.statistics().sampleCount == 0)
        #expect(try await setup.store.statistics().nightCount == 0)
    }

    @Test("Pulseira simulada não consegue gravar no banco real com rótulo demonstrativo")
    func demoOriginIsRefused() async throws {
        let setup = try await setUp()
        let driver = QCBandDriver(session: setup.session, origin: .demo)
        await #expect(throws: HealthStoreError.originNotAllowed(.demo)) {
            try await setup.engine.sync(with: driver, trigger: .manual)
        }
        #expect(try await setup.store.statistics().sampleCount == 0)
    }

    @Test("O progresso só avança e termina em 100%")
    func progress() async throws {
        let setup = try await setUp()
        let (stream, continuation) = AsyncStream.makeStream(of: SyncProgress.self)
        _ = try await setup.engine.sync(with: setup.driver, trigger: .manual) { continuation.yield($0) }
        continuation.finish()
        var fractions: [Double] = []
        for await progress in stream { fractions.append(progress.fraction) }
        #expect(fractions == fractions.sorted())
        #expect(fractions.last == 1)
    }
}
