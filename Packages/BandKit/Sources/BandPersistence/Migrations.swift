import Foundation

/// Evolução do banco. Regra: nunca editar uma migração já publicada; sempre acrescentar outra.
/// A versão aplicada fica em `PRAGMA user_version`.
enum Migrations {
    static let all: [String] = [version1]

    static func apply(to connection: SQLiteConnection) throws {
        let current = try connection.query("PRAGMA user_version", []) { $0.int(0) }.first ?? 0
        guard current <= all.count else {
            // Banco criado por uma versão mais nova do app: não tocar nos dados.
            throw HealthStoreError.newerDatabase(found: current, supported: all.count)
        }
        for version in current..<all.count {
            try connection.transaction {
                try connection.execute(all[version])
                try connection.execute("PRAGMA user_version = \(version + 1)")
            }
        }
    }

    // `day` é AAAAMMDD e `second` são segundos desde a meia-noite, ambos no relógio local do
    // momento da medição. Eles formam a chave de deduplicação: sincronizar de novo o mesmo
    // período, mesmo em outro fuso, atualiza a linha em vez de criar outra.
    private static let version1 = """
        CREATE TABLE meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        ) WITHOUT ROWID;

        CREATE TABLE band (
            id TEXT PRIMARY KEY,
            name TEXT,
            manufacturer TEXT,
            hardware TEXT,
            firmware TEXT,
            software TEXT,
            protocol TEXT,
            first_seen INTEGER NOT NULL,
            last_seen INTEGER NOT NULL
        ) WITHOUT ROWID;

        CREATE TABLE metric_sample (
            metric TEXT NOT NULL,
            day INTEGER NOT NULL,
            second INTEGER NOT NULL,
            origin TEXT NOT NULL,
            start INTEGER NOT NULL,
            duration INTEGER NOT NULL,
            value REAL NOT NULL,
            minimum REAL,
            maximum REAL,
            utc_offset INTEGER NOT NULL,
            quality INTEGER NOT NULL,
            sync_id INTEGER,
            PRIMARY KEY (metric, day, second, origin)
        ) WITHOUT ROWID;

        CREATE TABLE activity_interval (
            day INTEGER NOT NULL,
            second INTEGER NOT NULL,
            origin TEXT NOT NULL,
            start INTEGER NOT NULL,
            duration INTEGER NOT NULL,
            steps INTEGER NOT NULL,
            distance REAL NOT NULL,
            energy REAL NOT NULL,
            utc_offset INTEGER NOT NULL,
            sync_id INTEGER,
            PRIMARY KEY (day, second, origin)
        ) WITHOUT ROWID;

        CREATE TABLE daily_total (
            day INTEGER NOT NULL,
            origin TEXT NOT NULL,
            steps INTEGER NOT NULL,
            distance REAL NOT NULL,
            energy REAL NOT NULL,
            captured_at INTEGER NOT NULL,
            PRIMARY KEY (day, origin)
        ) WITHOUT ROWID;

        CREATE TABLE sleep_session (
            id INTEGER PRIMARY KEY,
            day INTEGER NOT NULL,
            start_minute INTEGER NOT NULL,
            end_minute INTEGER NOT NULL,
            start INTEGER NOT NULL,
            end INTEGER NOT NULL,
            is_nap INTEGER NOT NULL,
            origin TEXT NOT NULL,
            utc_offset INTEGER NOT NULL,
            sync_id INTEGER,
            UNIQUE (day, origin, is_nap, start_minute)
        );

        CREATE TABLE sleep_segment (
            session_id INTEGER NOT NULL REFERENCES sleep_session(id) ON DELETE CASCADE,
            position INTEGER NOT NULL,
            stage TEXT NOT NULL,
            start INTEGER NOT NULL,
            minutes INTEGER NOT NULL,
            PRIMARY KEY (session_id, position)
        ) WITHOUT ROWID;

        CREATE TABLE battery_reading (
            date INTEGER PRIMARY KEY,
            level INTEGER NOT NULL,
            is_charging INTEGER NOT NULL,
            origin TEXT NOT NULL
        );

        CREATE TABLE sync_run (
            id INTEGER PRIMARY KEY,
            started_at INTEGER NOT NULL,
            finished_at INTEGER,
            trigger TEXT NOT NULL,
            outcome TEXT NOT NULL,
            message TEXT
        );
        CREATE INDEX sync_run_started ON sync_run (started_at);

        CREATE TABLE sync_item (
            run_id INTEGER NOT NULL REFERENCES sync_run(id) ON DELETE CASCADE,
            category TEXT NOT NULL,
            outcome TEXT NOT NULL,
            records INTEGER NOT NULL,
            message TEXT,
            PRIMARY KEY (run_id, category)
        ) WITHOUT ROWID;

        -- Até onde cada categoria já foi baixada, para a sincronização incremental.
        CREATE TABLE day_state (
            category TEXT NOT NULL,
            day INTEGER NOT NULL,
            synced_at INTEGER NOT NULL,
            is_final INTEGER NOT NULL,
            PRIMARY KEY (category, day)
        ) WITHOUT ROWID;
        """
}
