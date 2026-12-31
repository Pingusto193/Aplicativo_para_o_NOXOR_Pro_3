import BandBluetooth
import BandCore
import BandPersistence
import BandProtocol
import BandSync
import Foundation
import Observation

/// Fonte de dados fictícios. Usa um banco próprio, só na memória, que recusa medições reais.
///
/// O controlador é o mesmo do app real, ligado a um rádio e a uma pulseira simulados: conectar,
/// sincronizar e diagnosticar na demonstração percorre o código verdadeiro, sem Bluetooth.
@MainActor
@Observable
public final class MockDataProvider: HealthDataProvider {
    public let isDemo = true
    public let scenario: DemoScenario
    public let controller: BandController
    @ObservationIgnored public let store: HealthStore
    @ObservationIgnored public let clock: BandClock
    public private(set) var isPrepared = false
    private var preparedRevision = 0
    @ObservationIgnored private let central: SimulatedCentral
    @ObservationIgnored private let replyDelay: Duration

    static let bandID = UUID(uuidString: "00000000-0000-4000-8000-00000000DE50")!
    static let otherID = UUID(uuidString: "00000000-0000-4000-8000-0000000007E2")!
    static let bandName = "Pulseira simulada"

    /// - Parameter replyDelay: demora de cada resposta, para o progresso ser visível como na vida real.
    public init(
        scenario: DemoScenario, clock: BandClock = BandClock(), replyDelay: Duration = .milliseconds(25)
    ) throws {
        self.scenario = scenario
        self.clock = clock
        self.replyDelay = replyDelay
        let store = try HealthStore(inMemory: .demo)
        let central = SimulatedCentral(entries: [])
        central.isInRange = scenario != .bandDisconnected
        central.rangeCheckInterval = .milliseconds(500)
        self.store = store
        self.central = central
        controller = BandController(
            central: central, store: store,
            preferences: InMemoryBandPreferences(
                rememberedBand: scenario == .noData
                    ? nil : RememberedBand(id: Self.bandID, name: Self.bandName)),
            clock: clock)
    }

    /// Gera e grava o histórico fictício fora da thread principal e liga a pulseira simulada.
    public func prepare() async throws {
        guard !isPrepared else { return }
        isPrepared = true
        let generator = DemoGenerator(scenario: scenario, now: clock.now(), timeZone: clock.timeZone())
        // Sem dados no app, a pulseira simulada ainda tem o que entregar: dá para ver a primeira
        // sincronização acontecer.
        let bandGenerator =
            scenario == .noData
            ? DemoGenerator(scenario: .typicalDay, now: clock.now(), timeZone: clock.timeZone()) : nil
        let (dataset, bandDataset) = await Task.detached(priority: .userInitiated) {
            let own = generator.generate()
            return (own, bandGenerator?.generate() ?? own)
        }.value
        try await store.save(dataset.samples)
        try await store.save(dataset.activity)
        try await store.save(dataset.sleep)
        if scenario != .noData { try await recordEarlierSync(at: generator.dataEnd) }

        makeBandsAvailable(content: SimulatedBandContent(dataset: bandDataset, today: clock.today))
        await controller.loadLastKnownStatus()
        preparedRevision = 1
        if controller.rememberedBand != nil { controller.activate() }
    }

    private func recordEarlierSync(at end: Date) async throws {
        let isAway = scenario == .bandDisconnected
        let last = isAway ? end : end.addingTimeInterval(-3 * 3_600)
        try await store.save(
            BatteryReading(date: last, level: isAway ? 23 : 78, isCharging: false, origin: .demo))
        try await store.save(
            BandIdentity(peripheralID: Self.bandID, advertisedName: Self.bandName), seenAt: last)
        let run = try await store.beginSync(trigger: .automatic, at: last.addingTimeInterval(-14))
        for category in DataCategory.allCases {
            try await store.record(.init(category: category, outcome: .updated, records: 24), in: run)
        }
        try await store.finishSync(run, outcome: .succeeded, at: last)
    }

    private func makeBandsAvailable(content: SimulatedBandContent) {
        let delay = replyDelay
        var unrelated = SimulatedBandFaults()
        unrelated.structure = .unrelated
        let unrelatedFaults = unrelated
        central.entries = [
            .init(
                peripheral: DiscoveredPeripheral(
                    id: Self.bandID, name: Self.bandName, rssi: -54,
                    advertisedServices: [GATTUUID(QCGATT.commandService)], lastSeen: clock.now())
            ) { SimulatedBand(id: Self.bandID, content: content, replyDelay: delay) },
            .init(
                peripheral: DiscoveredPeripheral(
                    id: Self.otherID, name: "Outro aparelho simulado", rssi: -81, lastSeen: clock.now())
            ) {
                SimulatedBand(id: Self.otherID, content: content, faults: unrelatedFaults, replyDelay: delay)
            },
        ]
    }

    public var status: BandStatus { controller.status }
    public var dataRevision: Int { preparedRevision + controller.dataRevision }

    public func refresh() async { await controller.sync(trigger: .manual) }
}
