import BandCore
import Foundation
import Testing

@testable import BandPersistence

let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
let lisbon = TimeZone(identifier: "Europe/Lisbon")!
let referenceDay = LocalDay(year: 2026, month: 12, day: 30)!

func sample(
    _ metric: MetricKind = .heartRate, day: LocalDay = referenceDay, minute: Int, value: Double,
    zone: TimeZone = saoPaulo, origin: DataOrigin = .deviceHistory
) -> MetricSample {
    let start = day.date(minutesFromMidnight: minute, in: zone)
    return MetricSample(
        metric: metric, start: start, duration: 300, value: value, day: day,
        utcOffset: zone.secondsFromGMT(for: start), origin: origin)
}

func interval(day: LocalDay = referenceDay, minute: Int, steps: Int) -> ActivityInterval {
    let start = day.date(minutesFromMidnight: minute, in: saoPaulo)
    return ActivityInterval(
        start: start, duration: 900, steps: steps, distanceMeters: Double(steps) * 0.7,
        activeEnergy: Double(steps) * 0.03, day: day, utcOffset: -10_800, origin: .deviceHistory)
}

func night(
    day: LocalDay = referenceDay, startMinute: Int = -30, blocks: [(SleepStage, Int)] = [(.light, 200), (.deep, 90), (.rem, 100)],
    zone: TimeZone = saoPaulo, isNap: Bool = false
) -> SleepSession {
    let start = day.date(minutesFromMidnight: startMinute, in: zone)
    var cursor = start
    let segments = blocks.map { stage, minutes in
        defer { cursor = cursor.addingTimeInterval(TimeInterval(minutes * 60)) }
        return SleepSegment(stage: stage, start: cursor, minutes: minutes)
    }
    return SleepSession(
        day: day, start: start, end: cursor, segments: segments, isNap: isNap,
        utcOffset: zone.secondsFromGMT(for: cursor), origin: .deviceHistory)
}

@Suite("Banco local")
struct HealthStoreTests {
    let today = DayRange(first: referenceDay, last: referenceDay)

    @Test("Sincronizar duas vezes não duplica; valor novo substitui o antigo")
    func deduplication() async throws {
        let store = try HealthStore(inMemory: .real)
        #expect(try await store.save([sample(minute: 0, value: 60), sample(minute: 5, value: 61)]) == 2)
        #expect(try await store.save([sample(minute: 0, value: 60), sample(minute: 5, value: 61)]) == 0)
        #expect(try await store.save([sample(minute: 5, value: 75)]) == 1)
        #expect(try await store.samples(.heartRate, in: today).map(\.value) == [60, 75])
    }

    @Test("Sincronizar de novo em outro fuso não cria cópias deslocadas")
    func timeZoneChange() async throws {
        let store = try HealthStore(inMemory: .real)
        try await store.save([sample(minute: 480, value: 60)])
        let original = try await store.samples(.heartRate, in: today)
        // A mesma posição da pulseira, convertida depois de viajar para Lisboa.
        #expect(try await store.save([sample(minute: 480, value: 60, zone: lisbon)]) == 0)
        try await store.save([sample(minute: 480, value: 62, zone: lisbon)])
        let after = try await store.samples(.heartRate, in: today)
        #expect(after.count == 1)
        #expect(after[0].value == 62)
        #expect(after[0].start == original[0].start)
        #expect(after[0].utcOffset == -10_800)
        #expect(after[0].minuteOfDay == 480)
    }

    @Test("Medição ao vivo convive com o histórico da mesma hora")
    func originsAreSeparate() async throws {
        let store = try HealthStore(inMemory: .real)
        try await store.save([sample(minute: 0, value: 60), sample(minute: 0, value: 72, origin: .deviceLive)])
        #expect(try await store.samples(.heartRate, in: today).count == 2)
    }

    @Test("Banco real recusa dado demonstrativo, e vice-versa")
    func demoNeverMixes() async throws {
        let real = try HealthStore(inMemory: .real)
        let demo = try HealthStore(inMemory: .demo)
        await #expect(throws: HealthStoreError.originNotAllowed(.demo)) {
            try await real.save([sample(minute: 0, value: 60, origin: .demo)])
        }
        await #expect(throws: HealthStoreError.originNotAllowed(.deviceHistory)) {
            try await demo.save([sample(minute: 0, value: 60)])
        }
        #expect(try await real.statistics().sampleCount == 0)
        #expect(try await demo.statistics().sampleCount == 0)
    }

    @Test("Resumo diário ignora valores implausíveis e usa os extremos informados")
    func dailySummaries() async throws {
        let store = try HealthStore(inMemory: .real)
        var oxygen = sample(.oxygenSaturation, minute: 60, value: 96)
        oxygen.minimum = 93
        oxygen.maximum = 99
        try await store.save([
            sample(minute: 0, value: 50), sample(minute: 5, value: 70), sample(minute: 10, value: 250), oxygen,
        ])
        let heart = try #require(try await store.dailySummaries(.heartRate, in: today).first)
        #expect(heart.average == 60 && heart.minimum == 50 && heart.maximum == 70 && heart.count == 2)
        let spo2 = try #require(try await store.dailySummaries(.oxygenSaturation, in: today).first)
        #expect(spo2.minimum == 93 && spo2.maximum == 99)
    }

    @Test("Atividade diária: vale o maior entre a soma e o total da pulseira")
    func dailyActivity() async throws {
        let store = try HealthStore(inMemory: .real)
        try await store.save([
            interval(minute: 480, steps: 100), interval(minute: 495, steps: 160), interval(minute: 600, steps: 90),
        ])
        var summary = try #require(try await store.dailyActivity(in: today).first)
        #expect(summary.steps == 350)
        #expect(summary.activeHours == 1)  // só a hora das 8h passou de 250

        let captured = Date(timeIntervalSince1970: 1_798_640_000)
        try await store.save([
            DailyActivityTotal(
                day: referenceDay, steps: 420, distanceMeters: 300, activeEnergy: 13, capturedAt: captured,
                origin: .deviceHistory)
        ])
        // Uma leitura mais antiga não pode sobrescrever a mais nova.
        try await store.save([
            DailyActivityTotal(
                day: referenceDay, steps: 10, distanceMeters: 5, activeEnergy: 1,
                capturedAt: captured.addingTimeInterval(-600), origin: .deviceHistory)
        ])
        summary = try #require(try await store.dailyActivity(in: today).first)
        #expect(summary.steps == 420)
    }

    @Test("Dia que só tem total também aparece")
    func totalWithoutIntervals() async throws {
        let store = try HealthStore(inMemory: .real)
        try await store.save([
            DailyActivityTotal(
                day: referenceDay, steps: 42, distanceMeters: 30, activeEnergy: 1, capturedAt: Date(),
                origin: .deviceHistory)
        ])
        #expect(try await store.dailyActivity(in: today).map(\.steps) == [42])
    }

    @Test("Noite parcial é substituída pela versão final; noite igual não muda nada")
    func sleepReplacement() async throws {
        let store = try HealthStore(inMemory: .real)
        #expect(try await store.save([night(blocks: [(.light, 120)])]) == 1)
        let final = night()
        #expect(try await store.save([final]) == 1)
        #expect(try await store.save([final]) == 0)
        #expect(try await store.save([night(zone: lisbon)]) == 0)
        let stored = try await store.sleep(in: today)
        #expect(stored == [final])
        #expect(stored[0].asleepMinutes == 390)
        #expect(stored[0].startMinute == -30)
    }

    @Test("Cochilos ficam separados da noite")
    func naps() async throws {
        let store = try HealthStore(inMemory: .real)
        try await store.save([night(), night(startMinute: 800, blocks: [(.light, 25)], isNap: true)])
        #expect(try await store.sleep(in: today).count == 1)
        #expect(try await store.sleep(in: today, includingNaps: true).count == 2)
    }

    @Test("Histórico de sincronização, inclusive execução interrompida")
    func syncHistory() async throws {
        let store = try HealthStore(inMemory: .real)
        let start = Date(timeIntervalSince1970: 1_798_600_000)
        let interrupted = try await store.beginSync(trigger: .automatic, at: start)
        #expect(try await store.lastSuccessfulSync() == nil)

        let second = try await store.beginSync(trigger: .manual, at: start.addingTimeInterval(60))
        try await store.record(.init(category: .sleep, outcome: .failed, records: 0, message: "sem resposta"), in: second)
        try await store.record(.init(category: .battery, outcome: .updated, records: 1), in: second)
        try await store.finishSync(second, outcome: .partial, at: start.addingTimeInterval(90))

        let runs = try await store.syncRuns()
        #expect(runs.map(\.id) == [second, interrupted])
        #expect(runs[1].outcome == .cancelled)
        #expect(runs[0].items.map(\.category) == [.battery, .sleep])
        #expect(try await store.lastSuccessfulSync() == start.addingTimeInterval(90))
    }

    @Test("Dias finalizados por categoria")
    func dayState() async throws {
        let store = try HealthStore(inMemory: .real)
        let range = DayRange(endingAt: referenceDay, count: 7)
        try await store.markDay(referenceDay, category: .heartRate, isFinal: false, at: Date())
        try await store.markDay(referenceDay.adding(days: -1), category: .heartRate, isFinal: true, at: Date())
        #expect(try await store.finalDays(for: .heartRate, in: range) == [referenceDay.adding(days: -1)])
        #expect(try await store.finalDays(for: .stress, in: range).isEmpty)
    }

    @Test("Pulseira: informação ausente não apaga a que já se conhecia")
    func bandIdentity() async throws {
        let store = try HealthStore(inMemory: .real)
        let id = UUID()
        try await store.save(
            BandIdentity(peripheralID: id, advertisedName: "Pulseira", firmwareRevision: "1.0"), seenAt: Date())
        try await store.save(BandIdentity(peripheralID: id), seenAt: Date())
        let band = try #require(try await store.latestBand())
        #expect(band.advertisedName == "Pulseira" && band.firmwareRevision == "1.0")
    }

    @Test("Excluir tudo não deixa nada para trás")
    func deletion() async throws {
        let store = try HealthStore(inMemory: .real)
        try await store.save([sample(minute: 0, value: 60)])
        try await store.save([night()])
        try await store.save([interval(minute: 0, steps: 10)])
        try await store.save(BatteryReading(date: Date(), level: 50, isCharging: false, origin: .deviceHistory))
        _ = try await store.beginSync(trigger: .manual, at: Date())
        try await store.deleteAllData()
        let statistics = try await store.statistics()
        #expect(statistics.sampleCount == 0 && statistics.nightCount == 0 && statistics.syncCount == 0)
        #expect(statistics.firstDay == nil)
        #expect(try await store.latestBattery() == nil)
    }
}

@Suite("Arquivo do banco e migrações")
struct StoreFileTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test("Os dados sobrevivem ao fechamento do app")
    func persistence() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("saude.sqlite")
        do {
            let store = try HealthStore(fileURL: url)
            try await store.save([sample(minute: 0, value: 60)])
        }
        let reopened = try HealthStore(fileURL: url)
        #expect(try await reopened.statistics().sampleCount == 1)
    }

    @Test("Banco de uma versão mais nova do app não é tocado")
    func newerDatabase() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("saude.sqlite")
        let connection = try SQLiteConnection(path: url.path)
        try connection.execute("PRAGMA user_version = 999")
        #expect(throws: HealthStoreError.newerDatabase(found: 999, supported: Migrations.all.count)) {
            try HealthStore(fileURL: url)
        }
    }

    @Test("Migração que falha é desfeita por inteiro")
    func rollback() throws {
        let connection = try SQLiteConnection(path: nil)
        #expect(throws: (any Error).self) {
            try connection.transaction {
                try connection.execute("CREATE TABLE teste (a INTEGER)")
                try connection.execute("COMANDO INVALIDO")
            }
        }
        #expect(try connection.query("SELECT name FROM sqlite_master") { $0.text(0) }.isEmpty)
    }
}

@Suite("Exportação")
struct ExportTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    func filledStore() async throws -> HealthStore {
        let store = try HealthStore(inMemory: .real)
        try await store.save([sample(minute: 450, value: 61), sample(.oxygenSaturation, minute: 60, value: 96.5)])
        try await store.save([interval(minute: 480, steps: 100)])
        try await store.save([night()])
        try await store.save(
            BandIdentity(peripheralID: UUID(), advertisedName: "Pulseira", firmwareRevision: "1.0"), seenAt: Date())
        return store
    }

    @Test("CSV abre no Excel em português: ponto e vírgula, vírgula decimal e acentos")
    func csv() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try await HealthExporter(store: filledStore()).export(
            .csv, in: DayRange(endingAt: referenceDay, count: 90), to: directory, timeZone: saoPaulo)
        let data = try Data(contentsOf: url)
        #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
        let text = String(decoding: data.dropFirst(3), as: UTF8.self)
        let lines = text.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(lines[0] == HealthExporter.csvHeader)
        #expect(lines.contains("frequencia_cardiaca;2026-12-30;2026-12-30T07:30:00-03:00;300;61;;;bpm;device_history;plausivel"))
        #expect(lines.contains { $0.hasPrefix("spo2;2026-12-30;2026-12-30T01:00:00-03:00;300;96,5;") })
        #expect(lines.contains { $0.hasPrefix("sono_leve;2026-12-30;2026-12-29T23:30:00-03:00;12000;200;") })
        // Cabeçalho, 2 medições, 3 linhas de atividade e 3 trechos de sono.
        #expect(lines.count == 9)
        #expect(!url.lastPathComponent.contains("DEMONSTRACAO"))
    }

    @Test("JSON é válido e não leva o identificador Bluetooth")
    func json() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try await filledStore()
        let url = try await HealthExporter(store: store).export(
            .json, in: DayRange(endingAt: referenceDay, count: 90), to: directory, timeZone: saoPaulo)
        let data = try Data(contentsOf: url)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let header = try #require(object["header"] as? [String: Any])
        #expect(header["format"] as? String == HealthExporter.jsonFormatName)
        #expect(header["isDemo"] as? Bool == false)
        #expect((object["samples"] as? [Any])?.count == 2)
        #expect((object["activity"] as? [Any])?.count == 1)
        let sleep = try #require((object["sleep"] as? [[String: Any]])?.first)
        #expect((sleep["segments"] as? [Any])?.count == 3)
        let id = try #require(try await store.latestBand()).peripheralID.uuidString
        #expect(!String(decoding: data, as: UTF8.self).contains(id))
    }

    @Test("Banco vazio gera arquivo válido; demonstração é marcada no nome")
    func emptyDemo() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try HealthStore(inMemory: .demo)
        let url = try await HealthExporter(store: store).export(
            .json, in: DayRange(endingAt: referenceDay, count: 1), to: directory)
        #expect(url.lastPathComponent.hasPrefix("DEMONSTRACAO-"))
        #expect(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) is [String: Any])
    }

    @Test("Blocos cobrem o intervalo inteiro, sem sobreposição")
    func chunks() {
        let range = DayRange(endingAt: referenceDay, count: 100)
        let chunks = HealthExporter.chunks(of: range)
        #expect(chunks.flatMap(\.days) == range.days)
    }
}
