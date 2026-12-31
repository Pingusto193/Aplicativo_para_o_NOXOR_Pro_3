import BandBluetooth
import BandCore
import BandPersistence
import BandSync
import Foundation
import Observation

/// Fonte de dados fictícios. Usa um banco próprio, só na memória, que recusa medições reais.
@MainActor
@Observable
public final class MockDataProvider: HealthDataProvider {
    public let isDemo = true
    public let scenario: DemoScenario
    @ObservationIgnored public let store: HealthStore
    @ObservationIgnored public let clock: BandClock
    public private(set) var status: BandStatus
    public private(set) var dataRevision = 0
    public private(set) var isPrepared = false

    public init(scenario: DemoScenario, clock: BandClock = BandClock()) throws {
        self.scenario = scenario
        self.clock = clock
        self.store = try HealthStore(inMemory: .demo)
        self.status = Self.status(for: scenario, clock: clock)
    }

    /// Gera e grava o histórico fictício fora da thread principal.
    public func prepare() async throws {
        guard !isPrepared else { return }
        let generator = DemoGenerator(scenario: scenario, now: clock.now(), timeZone: clock.timeZone())
        let dataset = await Task.detached(priority: .userInitiated) { generator.generate() }.value
        try await store.save(dataset.samples)
        try await store.save(dataset.activity)
        try await store.save(dataset.sleep)
        if let battery = status.battery { try await store.save(battery) }
        if let lastSync = status.lastSync {
            let run = try await store.beginSync(trigger: .automatic, at: lastSync.addingTimeInterval(-14))
            for category in DataCategory.allCases {
                try await store.record(.init(category: category, outcome: .updated, records: 24), in: run)
            }
            try await store.finishSync(run, outcome: .succeeded, at: lastSync)
        }
        isPrepared = true
        dataRevision += 1
    }

    /// Encena uma sincronização: nada é lido de nenhuma pulseira.
    public func refresh() async {
        guard scenario != .noData, scenario != .bandDisconnected else { return }
        let resting = BandConnectionState.syncCompleted(clock.now())
        for (index, category) in DataCategory.allCases.enumerated() {
            status.state = .syncing(
                SyncProgress(category: category, completed: index, total: DataCategory.allCases.count))
            try? await Task.sleep(for: .milliseconds(180))
            if Task.isCancelled { break }
        }
        status.state = resting
        status.lastSync = clock.now()
    }

    private static func status(for scenario: DemoScenario, clock: BandClock) -> BandStatus {
        let now = clock.now()
        func battery(_ level: Int, _ date: Date) -> BatteryReading {
            BatteryReading(date: date, level: level, isCharging: false, origin: .demo)
        }
        switch scenario {
        case .noData:
            return BandStatus(state: .disconnected(.neverPaired))
        case .bandDisconnected:
            let last = DemoGenerator(scenario: scenario, now: now, timeZone: clock.timeZone()).dataEnd
            return BandStatus(
                state: .disconnected(.waitingForBand), name: "Pulseira demonstrativa",
                battery: battery(23, last), lastSync: last)
        default:
            let last = now.addingTimeInterval(-12 * 60)
            return BandStatus(
                state: .syncCompleted(last), name: "Pulseira demonstrativa", battery: battery(76, last),
                lastSync: last)
        }
    }
}
