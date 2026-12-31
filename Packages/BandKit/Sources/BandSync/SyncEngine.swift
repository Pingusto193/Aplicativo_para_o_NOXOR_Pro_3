import BandBluetooth
import BandCore
import BandPersistence
import Foundation

/// Decide o que ainda precisa ser baixado.
public enum SyncPlanner {
    /// Tolerância depois da meia-noite: a pulseira pode fechar o último intervalo do dia só então.
    static let settlingTime: TimeInterval = 3 * 3_600

    /// Dias a pedir, do mais recente para o mais antigo, pulando os que já estão completos.
    public static func days(today: LocalDay, depth: Int, finalDays: Set<LocalDay>) -> [LocalDay] {
        (0..<max(1, depth)).map { today.adding(days: -$0) }.filter { !finalDays.contains($0) }
    }

    /// Um dia só é definitivo quando já acabou, com folga, e a resposta veio inteira.
    public static func isFinal(
        _ day: LocalDay, isComplete: Bool, now: Date, timeZone: TimeZone
    ) -> Bool {
        isComplete && now >= day.adding(days: 1).start(in: timeZone).addingTimeInterval(settlingTime)
    }
}

/// Sincronização incremental: pede só os dias que faltam, grava sem duplicar e registra o
/// resultado de cada categoria. Uma categoria com problema não impede as outras.
public actor SyncEngine {
    private let store: HealthStore
    private let clock: BandClock

    public init(store: HealthStore, clock: BandClock) {
        self.store = store
        self.clock = clock
    }

    private enum Interruption: Error {
        case linkLost(String)
        case cancelled
    }

    public func sync(
        with driver: any BandDriver, trigger: SyncRun.Trigger,
        categories: [DataCategory] = DataCategory.allCases,
        onProgress: @escaping @Sendable (SyncProgress) -> Void = { _ in }
    ) async throws -> SyncRun {
        let runID = try await store.beginSync(trigger: trigger, at: clock.now())
        let today = clock.today
        var plan: [(category: DataCategory, days: [LocalDay])] = []
        for category in categories {
            if category == .battery || driver.deliversAllDaysAtOnce(category) {
                plan.append((category, [today]))
            } else {
                let range = DayRange(endingAt: today, count: driver.historyDepth)
                let done = try await store.finalDays(for: category, in: range)
                plan.append(
                    (category, SyncPlanner.days(today: today, depth: driver.historyDepth, finalDays: done)))
            }
        }

        let total = plan.reduce(0) { $0 + $1.days.count }
        var completed = 0
        var items: [SyncRun.Item] = []
        var outcome: SyncRun.Outcome?
        var message: String?

        for step in plan {
            do {
                onProgress(SyncProgress(category: step.category, completed: completed, total: total))
                let before = completed
                let item = try await sync(step.category, days: step.days, with: driver, runID: runID) {
                    completed += 1
                    onProgress(SyncProgress(category: step.category, completed: completed, total: total))
                }
                completed = before + step.days.count
                try await store.record(item, in: runID)
                items.append(item)
            } catch Interruption.linkLost(let reason) {
                let item = SyncRun.Item(category: step.category, outcome: .failed, records: 0, message: reason)
                try await store.record(item, in: runID)
                items.append(item)
                outcome = items.contains { $0.outcome == .updated || $0.outcome == .partial } ? .partial : .failed
                message = reason
            } catch Interruption.cancelled {
                outcome = .cancelled
            }
            if outcome != nil { break }
        }

        let failures = items.filter { $0.outcome == .failed }
        let hasSuccess = items.contains { [.updated, .partial, .empty].contains($0.outcome) }
        let final = outcome ?? (failures.isEmpty ? .succeeded : hasSuccess ? .partial : .failed)
        if message == nil, !failures.isEmpty {
            message = "Sem resposta para: " + failures.map(\.category.label).joined(separator: ", ")
        }
        try await store.finishSync(runID, outcome: final, message: message, at: clock.now())
        return try await store.syncRuns(limit: 1).first
            ?? SyncRun(
                id: runID, startedAt: clock.now(), finishedAt: clock.now(), trigger: trigger,
                outcome: final, message: message, items: items)
    }

    private func sync(
        _ category: DataCategory, days: [LocalDay], with driver: any BandDriver, runID: Int,
        advance: () -> Void
    ) async throws -> SyncRun.Item {
        var records = 0
        var received = 0
        var isPartial = false
        do {
            if category == .battery {
                try await store.save(try await driver.readBattery(clock: clock))
                advance()
                return SyncRun.Item(category: category, outcome: .updated, records: 1)
            }
            for day in days {
                if Task.isCancelled { throw Interruption.cancelled }
                let allAtOnce = driver.deliversAllDaysAtOnce(category)
                let batch =
                    allAtOnce
                    ? try await driver.fetchAll(category, clock: clock)
                    : try await driver.fetch(category, day: day, clock: clock)
                received += batch.recordCount
                records += try await save(batch, runID: runID)
                if !batch.isComplete { isPartial = true }
                if !allAtOnce {
                    let isFinal = SyncPlanner.isFinal(
                        day, isComplete: batch.isComplete, now: clock.now(), timeZone: clock.timeZone())
                    try await store.markDay(day, category: category, isFinal: isFinal, at: clock.now())
                }
                advance()
            }
        } catch let error as BandSessionError {
            switch error {
            case .disconnected:
                throw Interruption.linkLost(error.message)
            case .unsupported, .channelMissing:
                return SyncRun.Item(
                    category: category, outcome: .unsupported, records: records, message: error.message)
            case .timeout, .blocked, .transport:
                // Se o primeiro dia não respondeu, insistir nos outros só faria a pessoa esperar.
                return SyncRun.Item(
                    category: category, outcome: received > 0 ? .partial : .failed, records: records,
                    message: error.message)
            }
        } catch is CancellationError {
            throw Interruption.cancelled
        }
        let outcome: SyncRun.Item.Outcome = isPartial ? .partial : received == 0 ? .empty : .updated
        return SyncRun.Item(category: category, outcome: outcome, records: records)
    }

    private func save(_ batch: BandBatch, runID: Int) async throws -> Int {
        var changed = try await store.save(batch.samples, syncID: runID)
        changed += try await store.save(batch.activity, syncID: runID)
        changed += try await store.save(batch.totals)
        changed += try await store.save(batch.sleep, syncID: runID)
        if let battery = batch.battery { try await store.save(battery) }
        return changed
    }
}
