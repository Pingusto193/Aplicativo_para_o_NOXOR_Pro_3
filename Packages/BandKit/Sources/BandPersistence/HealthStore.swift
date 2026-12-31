import BandCore
import Foundation

public enum HealthStoreError: Error, Equatable, Sendable {
    /// O arquivo foi criado por uma versão mais nova do app.
    case newerDatabase(found: Int, supported: Int)
    /// Tentativa de abrir um banco demonstrativo como real, ou o contrário.
    case kindMismatch(expected: HealthStore.Kind)
    /// Tentativa de gravar dado demonstrativo no banco real, ou o contrário.
    case originNotAllowed(DataOrigin)
}

public struct DailyMetricSummary: Hashable, Sendable, Identifiable {
    public var id: LocalDay { day }
    public let day: LocalDay
    public let average: Double
    public let minimum: Double
    public let maximum: Double
    public let count: Int

    public init(day: LocalDay, average: Double, minimum: Double, maximum: Double, count: Int) {
        self.day = day
        self.average = average
        self.minimum = minimum
        self.maximum = maximum
        self.count = count
    }
}

public struct DailyActivitySummary: Hashable, Sendable, Identifiable {
    public var id: LocalDay { day }
    public let day: LocalDay
    public let steps: Int
    public let distanceMeters: Double
    public let activeEnergy: Double
    /// Horas com pelo menos 250 passos (calculado pelo app).
    public let activeHours: Int

    public init(day: LocalDay, steps: Int, distanceMeters: Double, activeEnergy: Double, activeHours: Int) {
        self.day = day
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.activeEnergy = activeEnergy
        self.activeHours = activeHours
    }

    public static let stepsForActiveHour = 250
}

public struct SyncRun: Hashable, Sendable, Identifiable {
    public enum Trigger: String, Codable, Sendable { case manual, automatic, background }
    public enum Outcome: String, Codable, Sendable { case running, succeeded, partial, failed, cancelled }

    public struct Item: Hashable, Sendable, Identifiable {
        public enum Outcome: String, Codable, Sendable {
            case updated, empty, partial, unsupported, failed, skipped
        }
        public var id: DataCategory { category }
        public let category: DataCategory
        public let outcome: Outcome
        public let records: Int
        public let message: String?

        public init(category: DataCategory, outcome: Outcome, records: Int, message: String? = nil) {
            self.category = category
            self.outcome = outcome
            self.records = records
            self.message = message
        }
    }

    public let id: Int
    public let startedAt: Date
    public let finishedAt: Date?
    public let trigger: Trigger
    public let outcome: Outcome
    public let message: String?
    public let items: [Item]

    public init(
        id: Int, startedAt: Date, finishedAt: Date?, trigger: Trigger, outcome: Outcome,
        message: String?, items: [Item]
    ) {
        self.id = id
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.trigger = trigger
        self.outcome = outcome
        self.message = message
        self.items = items
    }
}

public struct StoreStatistics: Hashable, Sendable {
    public let firstDay: LocalDay?
    public let lastDay: LocalDay?
    public let sampleCount: Int
    public let activityCount: Int
    public let nightCount: Int
    public let syncCount: Int
}

/// Banco local de saúde. É um ator: todo acesso é serializado e fora da thread principal.
public actor HealthStore {
    public enum Kind: String, Sendable {
        case real
        /// Dados fictícios. Só existe na memória e nunca recebe medições verdadeiras.
        case demo

        func accepts(_ origin: DataOrigin) -> Bool { (origin == .demo) == (self == .demo) }
    }

    public nonisolated let kind: Kind
    private let database: SQLiteConnection
    private let fileURL: URL?

    /// Banco real, em arquivo.
    public init(fileURL: URL) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try self.init(path: fileURL.path, kind: .real, fileURL: fileURL)
        Self.protect(fileURL)
    }

    /// Banco temporário, usado pela demonstração e pelos testes.
    public init(inMemory kind: Kind) throws {
        try self.init(path: nil, kind: kind, fileURL: nil)
    }

    private init(path: String?, kind: Kind, fileURL: URL?) throws {
        let database = try SQLiteConnection(path: path)
        try database.execute("PRAGMA foreign_keys = ON; PRAGMA secure_delete = ON;")
        if path != nil {
            _ = try database.query("PRAGMA journal_mode = WAL", []) { $0.text(0) }
        }
        try Migrations.apply(to: database)
        let stored = try database.query("SELECT value FROM meta WHERE key = 'kind'", []) { $0.text(0) }.first
        if let stored {
            guard stored == kind.rawValue else { throw HealthStoreError.kindMismatch(expected: kind) }
        } else {
            try database.run("INSERT INTO meta (key, value) VALUES ('kind', ?)", [.text(kind.rawValue)])
        }
        self.database = database
        self.kind = kind
        self.fileURL = fileURL
    }

    /// Criptografia do iOS: o arquivo só pode ser lido depois do primeiro desbloqueio do aparelho.
    /// (A classe mais restrita impediria a sincronização com a tela bloqueada.)
    private static func protect(_ url: URL) {
        #if os(iOS)
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.setAttributes(
                    [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                    ofItemAtPath: url.path + suffix)
            }
        #endif
    }

    /// Inclui ou exclui o banco dos backups do iPhone (iCloud e computador).
    public func setIncludedInBackup(_ included: Bool) throws {
        guard let fileURL else { return }
        for suffix in ["", "-wal", "-shm"] {
            var url = URL(fileURLWithPath: fileURL.path + suffix)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            var values = URLResourceValues()
            values.isExcludedFromBackup = !included
            try url.setResourceValues(values)
        }
    }

    // MARK: Gravação

    private func check(_ origin: DataOrigin) throws {
        guard kind.accepts(origin) else { throw HealthStoreError.originNotAllowed(origin) }
    }

    /// Grava ou atualiza. Devolve quantas linhas foram inseridas ou mudaram de valor.
    ///
    /// Em conflito, o instante absoluto e o fuso originais são mantidos: valem os da primeira
    /// sincronização, feita mais perto da medição.
    @discardableResult
    public func save(_ samples: [MetricSample], syncID: Int? = nil) throws -> Int {
        guard !samples.isEmpty else { return 0 }
        for origin in Set(samples.map(\.origin)) { try check(origin) }
        return try database.transaction {
            var changed = 0
            for sample in samples {
                changed += try database.run(
                    """
                    INSERT INTO metric_sample
                        (metric, day, second, origin, start, duration, value, minimum, maximum, utc_offset, quality, sync_id)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (metric, day, second, origin) DO UPDATE SET
                        duration = excluded.duration, value = excluded.value, minimum = excluded.minimum,
                        maximum = excluded.maximum, quality = excluded.quality, sync_id = excluded.sync_id
                    WHERE value IS NOT excluded.value OR minimum IS NOT excluded.minimum
                        OR maximum IS NOT excluded.maximum OR duration IS NOT excluded.duration
                    """,
                    [
                        .text(sample.metric.rawValue), .init(sample.day.key),
                        .init(Self.localSecond(sample.start, offset: sample.utcOffset, day: sample.day)),
                        .text(sample.origin.rawValue), .init(sample.start), .init(Int(sample.duration)),
                        .real(sample.value), .init(sample.minimum), .init(sample.maximum),
                        .init(sample.utcOffset), .init(sample.quality.rawValue), .init(syncID),
                    ])
            }
            return changed
        }
    }

    @discardableResult
    public func save(_ intervals: [ActivityInterval], syncID: Int? = nil) throws -> Int {
        guard !intervals.isEmpty else { return 0 }
        for origin in Set(intervals.map(\.origin)) { try check(origin) }
        return try database.transaction {
            var changed = 0
            for interval in intervals {
                changed += try database.run(
                    """
                    INSERT INTO activity_interval
                        (day, second, origin, start, duration, steps, distance, energy, utc_offset, sync_id)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (day, second, origin) DO UPDATE SET
                        duration = excluded.duration, steps = excluded.steps, distance = excluded.distance,
                        energy = excluded.energy, sync_id = excluded.sync_id
                    WHERE steps IS NOT excluded.steps OR distance IS NOT excluded.distance
                        OR energy IS NOT excluded.energy OR duration IS NOT excluded.duration
                    """,
                    [
                        .init(interval.day.key),
                        .init(Self.localSecond(interval.start, offset: interval.utcOffset, day: interval.day)),
                        .text(interval.origin.rawValue), .init(interval.start), .init(Int(interval.duration)),
                        .init(interval.steps), .real(interval.distanceMeters), .real(interval.activeEnergy),
                        .init(interval.utcOffset), .init(syncID),
                    ])
            }
            return changed
        }
    }

    @discardableResult
    public func save(_ totals: [DailyActivityTotal]) throws -> Int {
        guard !totals.isEmpty else { return 0 }
        for origin in Set(totals.map(\.origin)) { try check(origin) }
        return try database.transaction {
            var changed = 0
            for total in totals {
                changed += try database.run(
                    """
                    INSERT INTO daily_total (day, origin, steps, distance, energy, captured_at)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT (day, origin) DO UPDATE SET
                        steps = excluded.steps, distance = excluded.distance, energy = excluded.energy,
                        captured_at = excluded.captured_at
                    WHERE excluded.captured_at >= captured_at
                    """,
                    [
                        .init(total.day.key), .text(total.origin.rawValue), .init(total.steps),
                        .real(total.distanceMeters), .real(total.activeEnergy), .init(total.capturedAt),
                    ])
            }
            return changed
        }
    }

    /// Grava sessões de sono. A pulseira pode corrigir a noite depois (por exemplo, quando a
    /// primeira sincronização aconteceu durante o sono): nesse caso a versão nova substitui a antiga.
    @discardableResult
    public func save(_ sessions: [SleepSession], syncID: Int? = nil) throws -> Int {
        guard !sessions.isEmpty else { return 0 }
        for origin in Set(sessions.map(\.origin)) { try check(origin) }
        return try database.transaction {
            var changed = 0
            for session in sessions {
                let existing = try storedSessions(
                    where: "day = ? AND origin = ? AND is_nap = ?",
                    [.init(session.day.key), .text(session.origin.rawValue), .init(session.isNap ? 1 : 0)]
                )
                if session.isNap {
                    if existing.contains(where: { Self.sameContent($0.session, session) }) { continue }
                    try database.run(
                        """
                        DELETE FROM sleep_session
                        WHERE day = ? AND origin = ? AND is_nap = 1 AND start_minute = ?
                        """,
                        [.init(session.day.key), .text(session.origin.rawValue), .init(session.startMinute)])
                } else {
                    if existing.count == 1, Self.sameContent(existing[0].session, session) { continue }
                    try database.run(
                        "DELETE FROM sleep_session WHERE day = ? AND origin = ? AND is_nap = 0",
                        [.init(session.day.key), .text(session.origin.rawValue)])
                }
                try insert(session, syncID: syncID)
                changed += 1
            }
            return changed
        }
    }

    /// Compara no relógio local, ignorando fuso: é o que a pulseira realmente informou.
    private static func sameContent(_ lhs: SleepSession, _ rhs: SleepSession) -> Bool {
        lhs.startMinute == rhs.startMinute && lhs.endMinute == rhs.endMinute
            && lhs.segments.map(\.stage) == rhs.segments.map(\.stage)
            && lhs.segments.map(\.minutes) == rhs.segments.map(\.minutes)
    }

    private func insert(_ session: SleepSession, syncID: Int?) throws {
        try database.run(
            """
            INSERT INTO sleep_session
                (day, start_minute, end_minute, start, end, is_nap, origin, utc_offset, sync_id)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            [
                .init(session.day.key), .init(session.startMinute), .init(session.endMinute),
                .init(session.start), .init(session.end), .init(session.isNap ? 1 : 0),
                .text(session.origin.rawValue), .init(session.utcOffset), .init(syncID),
            ])
        let id = database.lastInsertedRowID
        for (position, segment) in session.segments.enumerated() {
            try database.run(
                "INSERT INTO sleep_segment (session_id, position, stage, start, minutes) VALUES (?, ?, ?, ?, ?)",
                [
                    .init(id), .init(position), .text(segment.stage.rawValue), .init(segment.start),
                    .init(segment.minutes),
                ])
        }
    }

    public func save(_ reading: BatteryReading) throws {
        try check(reading.origin)
        try database.run(
            "INSERT OR REPLACE INTO battery_reading (date, level, is_charging, origin) VALUES (?, ?, ?, ?)",
            [
                .init(reading.date), .init(reading.level), .init(reading.isCharging ? 1 : 0),
                .text(reading.origin.rawValue),
            ])
    }

    public func save(_ band: BandIdentity, seenAt date: Date) throws {
        try database.run(
            """
            INSERT INTO band (id, name, manufacturer, hardware, firmware, software, protocol, first_seen, last_seen)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (id) DO UPDATE SET
                name = COALESCE(excluded.name, name),
                manufacturer = COALESCE(excluded.manufacturer, manufacturer),
                hardware = COALESCE(excluded.hardware, hardware),
                firmware = COALESCE(excluded.firmware, firmware),
                software = COALESCE(excluded.software, software),
                protocol = COALESCE(excluded.protocol, protocol),
                last_seen = excluded.last_seen
            """,
            [
                .text(band.peripheralID.uuidString), .init(band.advertisedName), .init(band.manufacturer),
                .init(band.hardwareRevision), .init(band.firmwareRevision), .init(band.softwareRevision),
                .init(band.protocolID), .init(date), .init(date),
            ])
    }

    // MARK: Consulta

    public func samples(_ metric: MetricKind, in range: DayRange) throws -> [MetricSample] {
        try database.query(
            """
            SELECT start, duration, value, minimum, maximum, day, utc_offset, origin, quality
            FROM metric_sample WHERE metric = ? AND day BETWEEN ? AND ? ORDER BY day, second
            """,
            [.text(metric.rawValue), .init(range.first.key), .init(range.last.key)]
        ) { row in
            MetricSample(
                metric: metric, start: row.date(0), duration: TimeInterval(row.int(1)),
                value: row.double(2), minimum: row.optionalDouble(3), maximum: row.optionalDouble(4),
                day: LocalDay(key: row.int(5))!, utcOffset: row.int(6),
                origin: DataOrigin(rawValue: row.text(7)) ?? .deviceHistory,
                quality: SampleQuality(rawValue: row.int(8)) ?? .plausible)
        }
    }

    /// Só o necessário para cálculos sobre períodos longos, sem os valores implausíveis.
    public func points(_ metric: MetricKind, in range: DayRange) throws -> [MetricPoint] {
        try database.query(
            """
            SELECT day, second, start, value FROM metric_sample
            WHERE metric = ? AND day BETWEEN ? AND ? AND quality = 0 ORDER BY day, second
            """,
            [.text(metric.rawValue), .init(range.first.key), .init(range.last.key)]
        ) { row in
            MetricPoint(
                day: LocalDay(key: row.int(0))!, minuteOfDay: row.int(1) / 60, start: row.date(2),
                value: row.double(3))
        }
    }

    /// Resumo por dia, calculado pelo banco. Valores fora da faixa plausível não entram.
    public func dailySummaries(
        _ metric: MetricKind, in range: DayRange
    ) throws -> [DailyMetricSummary] {
        try database.query(
            """
            SELECT day, AVG(value), MIN(COALESCE(minimum, value)), MAX(COALESCE(maximum, value)), COUNT(*)
            FROM metric_sample
            WHERE metric = ? AND day BETWEEN ? AND ? AND quality = 0
            GROUP BY day ORDER BY day
            """,
            [.text(metric.rawValue), .init(range.first.key), .init(range.last.key)]
        ) { row in
            DailyMetricSummary(
                day: LocalDay(key: row.int(0))!, average: row.double(1), minimum: row.double(2),
                maximum: row.double(3), count: row.int(4))
        }
    }

    public func activity(in range: DayRange) throws -> [ActivityInterval] {
        try database.query(
            """
            SELECT start, duration, steps, distance, energy, day, utc_offset, origin
            FROM activity_interval WHERE day BETWEEN ? AND ? ORDER BY day, second
            """,
            [.init(range.first.key), .init(range.last.key)]
        ) { row in
            ActivityInterval(
                start: row.date(0), duration: TimeInterval(row.int(1)), steps: row.int(2),
                distanceMeters: row.double(3), activeEnergy: row.double(4),
                day: LocalDay(key: row.int(5))!, utcOffset: row.int(6),
                origin: DataOrigin(rawValue: row.text(7)) ?? .deviceHistory)
        }
    }

    /// Atividade por dia. Entre a soma dos intervalos e o total informado pela pulseira vale o
    /// maior: o total inclui o intervalo em andamento, que ainda não tem registro próprio.
    public func dailyActivity(in range: DayRange) throws -> [DailyActivitySummary] {
        try database.query(
            """
            WITH hourly AS (
                SELECT day, second / 3600 AS hour, SUM(steps) AS steps, SUM(distance) AS distance,
                       SUM(energy) AS energy
                FROM activity_interval WHERE day BETWEEN ?1 AND ?2 GROUP BY day, hour
            ), summed AS (
                SELECT day, SUM(steps) AS steps, SUM(distance) AS distance, SUM(energy) AS energy,
                       SUM(steps >= ?3) AS hours
                FROM hourly GROUP BY day
            ), reported AS (
                SELECT day, MAX(steps) AS steps, MAX(distance) AS distance, MAX(energy) AS energy
                FROM daily_total WHERE day BETWEEN ?1 AND ?2 GROUP BY day
            ), days AS (
                SELECT day FROM summed UNION SELECT day FROM reported
            )
            SELECT days.day,
                   MAX(COALESCE(summed.steps, 0), COALESCE(reported.steps, 0)),
                   MAX(COALESCE(summed.distance, 0), COALESCE(reported.distance, 0)),
                   MAX(COALESCE(summed.energy, 0), COALESCE(reported.energy, 0)),
                   COALESCE(summed.hours, 0)
            FROM days LEFT JOIN summed USING (day) LEFT JOIN reported USING (day)
            ORDER BY days.day
            """,
            [
                .init(range.first.key), .init(range.last.key),
                .init(DailyActivitySummary.stepsForActiveHour),
            ]
        ) { row in
            DailyActivitySummary(
                day: LocalDay(key: row.int(0))!, steps: row.int(1), distanceMeters: row.double(2),
                activeEnergy: row.double(3), activeHours: row.int(4))
        }
    }

    /// Sessões cujo dia de acordar está no intervalo, da mais antiga para a mais recente.
    public func sleep(in range: DayRange, includingNaps: Bool = false) throws -> [SleepSession] {
        try storedSessions(
            where: "day BETWEEN ? AND ?" + (includingNaps ? "" : " AND is_nap = 0"),
            [.init(range.first.key), .init(range.last.key)]
        ).map(\.session)
    }

    private struct StoredSession {
        let id: Int
        var session: SleepSession
    }

    private func storedSessions(where condition: String, _ parameters: [SQLValue]) throws -> [StoredSession] {
        var sessions = try database.query(
            """
            SELECT id, day, start, end, is_nap, origin, utc_offset
            FROM sleep_session WHERE \(condition) ORDER BY start
            """, parameters
        ) { row in
            StoredSession(
                id: row.int(0),
                session: SleepSession(
                    day: LocalDay(key: row.int(1))!, start: row.date(2), end: row.date(3),
                    segments: [], isNap: row.int(4) == 1, utcOffset: row.int(6),
                    origin: DataOrigin(rawValue: row.text(5)) ?? .deviceHistory))
        }
        guard !sessions.isEmpty else { return [] }
        let segments = try database.query(
            """
            SELECT session_id, stage, start, minutes FROM sleep_segment
            WHERE session_id IN (SELECT id FROM sleep_session WHERE \(condition))
            ORDER BY session_id, position
            """, parameters
        ) { row in
            (
                row.int(0),
                SleepSegment(
                    stage: SleepStage(rawValue: row.text(1)) ?? .light, start: row.date(2),
                    minutes: row.int(3))
            )
        }
        let grouped = Dictionary(grouping: segments, by: \.0)
        for index in sessions.indices {
            sessions[index].session.segments = grouped[sessions[index].id]?.map(\.1) ?? []
        }
        return sessions
    }

    public func latestBattery() throws -> BatteryReading? {
        try database.query(
            "SELECT date, level, is_charging, origin FROM battery_reading ORDER BY date DESC LIMIT 1"
        ) { row in
            BatteryReading(
                date: row.date(0), level: row.int(1), isCharging: row.int(2) == 1,
                origin: DataOrigin(rawValue: row.text(3)) ?? .deviceHistory)
        }.first
    }

    public func latestBand() throws -> BandIdentity? {
        try database.query(
            """
            SELECT id, name, manufacturer, hardware, firmware, software, protocol
            FROM band ORDER BY last_seen DESC LIMIT 1
            """
        ) { row in
            BandIdentity(
                peripheralID: UUID(uuidString: row.text(0)) ?? UUID(), advertisedName: row.optionalText(1),
                hardwareRevision: row.optionalText(3), firmwareRevision: row.optionalText(4),
                softwareRevision: row.optionalText(5), manufacturer: row.optionalText(2),
                protocolID: row.optionalText(6))
        }.first
    }

    public func statistics() throws -> StoreStatistics {
        func count(_ table: String, _ condition: String = "1") throws -> Int {
            try database.query("SELECT COUNT(*) FROM \(table) WHERE \(condition)") { $0.int(0) }.first ?? 0
        }
        let span = try database.query(
            """
            SELECT MIN(day), MAX(day) FROM (
                SELECT day FROM metric_sample UNION SELECT day FROM activity_interval
                UNION SELECT day FROM sleep_session)
            """
        ) { row in row.isNull(0) ? nil : (row.int(0), row.int(1)) }.first ?? nil
        return StoreStatistics(
            firstDay: span.flatMap { LocalDay(key: $0.0) }, lastDay: span.flatMap { LocalDay(key: $0.1) },
            sampleCount: try count("metric_sample"), activityCount: try count("activity_interval"),
            nightCount: try count("sleep_session", "is_nap = 0"), syncCount: try count("sync_run"))
    }

    // MARK: Sincronização

    public func beginSync(trigger: SyncRun.Trigger, at date: Date) throws -> Int {
        // Uma execução anterior interrompida (app encerrado) não pode ficar "em andamento".
        try database.run(
            "UPDATE sync_run SET outcome = 'cancelled', finished_at = started_at WHERE outcome = 'running'")
        try database.run(
            "INSERT INTO sync_run (started_at, trigger, outcome) VALUES (?, ?, 'running')",
            [.init(date), .text(trigger.rawValue)])
        return database.lastInsertedRowID
    }

    public func record(_ item: SyncRun.Item, in syncID: Int) throws {
        try database.run(
            "INSERT OR REPLACE INTO sync_item (run_id, category, outcome, records, message) VALUES (?, ?, ?, ?, ?)",
            [
                .init(syncID), .text(item.category.rawValue), .text(item.outcome.rawValue),
                .init(item.records), .init(item.message),
            ])
    }

    public func finishSync(
        _ syncID: Int, outcome: SyncRun.Outcome, message: String? = nil, at date: Date
    ) throws {
        try database.run(
            "UPDATE sync_run SET finished_at = ?, outcome = ?, message = ? WHERE id = ?",
            [.init(date), .text(outcome.rawValue), .init(message), .init(syncID)])
    }

    public func syncRuns(limit: Int = 30) throws -> [SyncRun] {
        let items = try database.query(
            """
            SELECT run_id, category, outcome, records, message FROM sync_item
            WHERE run_id IN (SELECT id FROM sync_run ORDER BY started_at DESC, id DESC LIMIT ?)
            """, [.init(limit)]
        ) { row -> (Int, SyncRun.Item)? in
            guard let category = DataCategory(rawValue: row.text(1)),
                let outcome = SyncRun.Item.Outcome(rawValue: row.text(2))
            else { return nil }
            return (
                row.int(0),
                SyncRun.Item(
                    category: category, outcome: outcome, records: row.int(3), message: row.optionalText(4))
            )
        }.compactMap { $0 }
        let grouped = Dictionary(grouping: items, by: \.0)
        let order = DataCategory.allCases
        return try database.query(
            """
            SELECT id, started_at, finished_at, trigger, outcome, message FROM sync_run
            ORDER BY started_at DESC, id DESC LIMIT ?
            """, [.init(limit)]
        ) { row in
            SyncRun(
                id: row.int(0), startedAt: row.date(1), finishedAt: row.optionalDate(2),
                trigger: SyncRun.Trigger(rawValue: row.text(3)) ?? .manual,
                outcome: SyncRun.Outcome(rawValue: row.text(4)) ?? .failed, message: row.optionalText(5),
                items: (grouped[row.int(0)] ?? []).map(\.1).sorted {
                    order.firstIndex(of: $0.category)! < order.firstIndex(of: $1.category)!
                })
        }
    }

    /// Última vez em que algum dado chegou com sucesso.
    public func lastSuccessfulSync() throws -> Date? {
        try database.query(
            """
            SELECT finished_at FROM sync_run WHERE outcome IN ('succeeded', 'partial')
            ORDER BY finished_at DESC LIMIT 1
            """
        ) { $0.date(0) }.first
    }

    /// Dias já baixados por completo, que não precisam ser pedidos de novo.
    public func finalDays(for category: DataCategory, in range: DayRange) throws -> Set<LocalDay> {
        Set(
            try database.query(
                "SELECT day FROM day_state WHERE category = ? AND is_final = 1 AND day BETWEEN ? AND ?",
                [.text(category.rawValue), .init(range.first.key), .init(range.last.key)]
            ) { LocalDay(key: $0.int(0))! })
    }

    public func markDay(
        _ day: LocalDay, category: DataCategory, isFinal: Bool, at date: Date
    ) throws {
        try database.run(
            "INSERT OR REPLACE INTO day_state (category, day, synced_at, is_final) VALUES (?, ?, ?, ?)",
            [.text(category.rawValue), .init(day.key), .init(date), .init(isFinal ? 1 : 0)])
    }

    // MARK: Exclusão

    /// Apaga definitivamente todas as medições e o histórico de sincronização.
    /// `secure_delete` sobrescreve as páginas; `VACUUM` devolve o espaço.
    public func deleteAllData() throws {
        try database.transaction {
            for table in [
                "metric_sample", "activity_interval", "daily_total", "sleep_segment", "sleep_session",
                "battery_reading", "sync_item", "sync_run", "day_state", "band",
            ] {
                try database.execute("DELETE FROM \(table)")
            }
        }
        try database.execute("VACUUM")
        if fileURL != nil { try database.execute("PRAGMA wal_checkpoint(TRUNCATE)") }
    }

    private static func localSecond(_ date: Date, offset: Int, day: LocalDay) -> Int {
        Int(date.timeIntervalSince1970.rounded(.down)) + offset - day.daysSinceEpoch * 86_400
    }
}
