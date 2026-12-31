import BandCore
import BandDemo
import BandProtocol
import Foundation
import Testing

@testable import BandBluetooth

let zone = TimeZone(identifier: "America/Sao_Paulo")!
let today = LocalDay(year: 2026, month: 12, day: 30)!
/// 30/12/2026, 21h30 em São Paulo.
let fixedNow = today.date(minutesFromMidnight: 21 * 60 + 30, in: zone)
let fixedClock = BandClock.fixed(fixedNow, zone)

/// Gerado uma vez só: repetir em cada teste ocuparia o processador e estouraria os prazos curtos dos outros.
private let typicalContent = SimulatedBandContent(
    dataset: DemoGenerator(scenario: .typicalDay, now: fixedNow, timeZone: zone).generate(), today: today)

func demoContent() -> SimulatedBandContent { typicalContent }

func openSession(
    _ faults: SimulatedBandFaults = .init(), content: SimulatedBandContent? = nil
) async throws -> (SimulatedBand, BandSession) {
    let band = SimulatedBand(content: content ?? demoContent(), faults: faults)
    let session = BandSession(link: band, timing: .testing, log: BandLog())
    _ = try await session.prepare()
    return (band, session)
}

@Suite("Sessão: pedidos, fila e falhas")
struct BandSessionTests {
    @Test("Lê a bateria com um único quadro conhecido")
    func battery() async throws {
        let (band, session) = try await openSession()
        let battery = try await session.perform(.battery, collecting: QCBattery.collector)
        #expect(battery.level == 76)
        #expect(band.receivedWrites == [QCRequest.battery.bytes])
    }

    @Test("Escreve sem confirmação; com confirmação só se for a única forma")
    func writeMode() async throws {
        let (usual, session) = try await openSession()
        _ = try await session.perform(.battery, collecting: QCBattery.collector)
        #expect(usual.acknowledgedWriteCount == 0)

        var faults = SimulatedBandFaults()
        faults.requiresAcknowledgedWrites = true
        let (strict, other) = try await openSession(faults)
        _ = try await other.perform(.battery, collecting: QCBattery.collector)
        _ = try await other.perform(.oxygenHistory, collecting: BulkCollector.oxygen)
        #expect(strict.acknowledgedWriteCount == strict.receivedWrites.count)
    }

    @Test("Pedidos simultâneos são atendidos um de cada vez, sem trocar respostas")
    func queue() async throws {
        let (band, session) = try await openSession()
        async let battery = session.perform(.battery, collecting: QCBattery.collector)
        async let heart = session.perform(
            .heartRateHistory(day: today), collecting: HeartRateHistoryCollector())
        async let summary = session.perform(.todaySummary, collecting: QCTodaySummary.collector)
        async let oxygen = session.perform(.oxygenHistory, collecting: BulkCollector.oxygen)
        let results = try await (battery, heart, summary, oxygen)
        #expect(results.0.level == 76)
        #expect(results.1.points.count == 21 * 12 + 7)
        #expect(results.2.steps > 1_000)
        #expect(results.3.count == 7)
        #expect(band.receivedWrites.count == 4)
    }

    @Test("Comando sem resposta termina em prazo esgotado e não trava o próximo")
    func timeout() async throws {
        var faults = SimulatedBandFaults()
        faults.silentCommands = [0x48]
        let (_, session) = try await openSession(faults)
        await #expect(throws: BandSessionError.timeout(request: "Totais de hoje")) {
            try await session.perform(.todaySummary, collecting: QCTodaySummary.collector)
        }
        #expect(try await session.perform(.battery, collecting: QCBattery.collector).level == 76)
    }

    @Test("Canal detalhado que recusa a assinatura não derruba o resto da conexão")
    func refusedDetailedChannel() async throws {
        var faults = SimulatedBandFaults()
        faults.refusesBulkNotifications = true
        let (band, session) = try await openSession(faults)
        #expect(await session.hasChannel(.command))
        #expect(await !session.hasChannel(.bulk))
        #expect(try await session.perform(.battery, collecting: QCBattery.collector).level == 76)
        await #expect(throws: BandSessionError.channelMissing(.bulk)) {
            try await session.perform(.sleepHistory, collecting: BulkCollector.sleep)
        }
        #expect(band.receivedWrites == [QCRequest.battery.bytes])
    }

    @Test("Resposta com bit de erro vira “não suportado”")
    func unsupported() async throws {
        var faults = SimulatedBandFaults()
        faults.unsupportedCommands = [0x39]
        let (_, session) = try await openSession(faults)
        await #expect(throws: BandSessionError.unsupported(request: "Histórico de HRV")) {
            try await session.perform(.hrvHistory(daysAgo: 0), collecting: SlotHistoryCollector.hrv(daysAgo: 0))
        }
    }

    @Test("Pacote perdido: aproveita o resto, na posição certa, e marca como incompleto")
    func droppedPacket() async throws {
        var faults = SimulatedBandFaults()
        faults.droppedPackets = [0x15: [5]]
        let yesterday = today.adding(days: -1)
        let (_, session) = try await openSession(faults)
        let partial = try await session.perform(
            .heartRateHistory(day: yesterday), collecting: HeartRateHistoryCollector())
        #expect(!partial.isComplete)
        #expect(partial.points.count == 288 - 13)

        let (_, intact) = try await openSession()
        let whole = try await intact.perform(
            .heartRateHistory(day: yesterday), collecting: HeartRateHistoryCollector())
        #expect(whole.isComplete)
        let reference = Dictionary(uniqueKeysWithValues: whole.points.map { ($0.minute, $0.value) })
        #expect(partial.points.allSatisfy { reference[$0.minute] == $0.value })
    }

    @Test("Queda no meio do pedido devolve erro de conexão, inclusive para quem estava na fila")
    func disconnection() async throws {
        var faults = SimulatedBandFaults()
        faults.disconnectAfterWrites = 1
        let (_, session) = try await openSession(faults)
        let first = Task { try await session.perform(.battery, collecting: QCBattery.collector).level }
        let second = Task { try await session.perform(.todaySummary, collecting: QCTodaySummary.collector).steps }
        await #expect(throws: BandSessionError.disconnected) { _ = try await first.value }
        await #expect(throws: BandSessionError.disconnected) { _ = try await second.value }
    }

    @Test("Cancelar um pedido libera a fila")
    func cancellation() async throws {
        var faults = SimulatedBandFaults()
        faults.silentCommands = [0x48]
        let (_, session) = try await openSession(faults)
        let task = Task { try await session.perform(.todaySummary, collecting: QCTodaySummary.collector) }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(try await session.perform(.battery, collecting: QCBattery.collector).level == 76)
    }

    @Test("Quadros longos chegam em pedaços de qualquer tamanho", arguments: [1, 7, 20, 180, 5_000])
    func fragmentation(size: Int) async throws {
        var faults = SimulatedBandFaults()
        faults.bulkFragmentSize = size
        let (_, session) = try await openSession(faults)
        let nights = try await session.perform(.sleepHistory, collecting: BulkCollector.sleep)
        #expect(nights.count == 7)
        #expect(nights.allSatisfy { $0.unexplainedMinutes == 0 })
    }

    @Test("Sem o canal detalhado, o pedido falha na hora em vez de esperar")
    func missingChannel() async throws {
        var faults = SimulatedBandFaults()
        faults.structure = .commandChannelOnly
        let (band, session) = try await openSession(faults)
        await #expect(throws: BandSessionError.channelMissing(.bulk)) {
            try await session.perform(.sleepHistory, collecting: BulkCollector.sleep)
        }
        #expect(band.receivedWrites.isEmpty)
    }

    @Test("Canal detalhado que exige abertura de sessão só responde depois dela")
    func detailedSession() async throws {
        var faults = SimulatedBandFaults()
        faults.bulkRequiresSession = true
        let (_, session) = try await openSession(faults)
        await #expect(throws: BandSessionError.timeout(request: "Histórico de sono")) {
            try await session.perform(.sleepHistory, collecting: BulkCollector.sleep)
        }
        let confirmed = await session.openDetailedSession()
        #expect(confirmed)
        #expect(try await session.perform(.sleepHistory, collecting: BulkCollector.sleep).count == 7)
    }

    @Test("Medição ao vivo entrega leituras e sempre manda desligar o sensor")
    func live() async throws {
        let (band, session) = try await openSession()
        var estimator = LiveHeartRateEstimator()
        var values: [Int] = []
        for try await reading in session.live(.heartRate, limit: .seconds(5)) {
            if let bpm = estimator.observe(reading) { values.append(bpm) }
            if values.count == 5 { break }
        }
        #expect(values.count == 5)
        #expect(values.allSatisfy { (58...68).contains($0) })
        // A ordem de parar sai logo depois que o consumidor desiste.
        try await Task.sleep(for: .milliseconds(80))
        #expect(band.receivedWrites.last == QCRequest.stopLive(.heartRate).bytes)
        #expect(try await session.perform(.battery, collecting: QCBattery.collector).level == 76)
    }

    @Test("Avisos espontâneos vão para o canal próprio e não confundem o pedido em andamento")
    func notices() async throws {
        let (band, session) = try await openSession()
        band.pushBatteryNotice()
        let timeline = try await session.perform(
            .heartRateHistory(day: today), collecting: HeartRateHistoryCollector())
        #expect(!timeline.points.isEmpty)
        var iterator = session.notices.makeAsyncIterator()
        #expect(await iterator.next() == .battery(level: 76, isCharging: false))
    }
}

@Suite("Driver: conversão para o domínio do app")
struct QCBandDriverTests {
    @Test("Cada categoria volta com os mesmos valores que a pulseira guardava")
    func roundTrip() async throws {
        let dataset = DemoGenerator(scenario: .typicalDay, now: fixedNow, timeZone: zone).generate()
        let (_, session) = try await openSession()
        let driver = QCBandDriver(session: session)
        let yesterday = today.adding(days: -1)

        for (category, metric) in [
            (DataCategory.heartRate, MetricKind.heartRate), (.stress, .stress),
            (.heartRateVariability, .heartRateVariability),
        ] {
            for day in [today, yesterday] {
                let batch = try await driver.fetch(category, day: day, clock: fixedClock)
                let expected = dataset.samples.filter { $0.metric == metric && $0.day == day }
                #expect(batch.isComplete)
                #expect(batch.samples.map(\.start) == expected.map(\.start), "\(metric) \(day)")
                #expect(batch.samples.map(\.value) == expected.map(\.value), "\(metric) \(day)")
                #expect(batch.samples.allSatisfy { $0.origin == .deviceHistory && $0.day == day })
            }
        }

        let activity = try await driver.fetch(.activity, day: yesterday, clock: fixedClock)
        let expectedActivity = dataset.activity.filter { $0.day == yesterday }
        #expect(activity.activity.map(\.steps) == expectedActivity.map(\.steps))
        #expect(activity.activity.map(\.activeEnergy) == expectedActivity.map(\.activeEnergy))
        #expect(activity.totals.isEmpty)

        let oxygen = try await driver.fetchAll(.oxygenSaturation, clock: fixedClock)
        let range = DayRange(endingAt: today, count: 7)
        let expectedOxygen = dataset.samples.filter {
            $0.metric == .oxygenSaturation && range.contains($0.day)
        }
        #expect(Set(oxygen.samples.map(\.start)) == Set(expectedOxygen.map(\.start)))
        #expect(oxygen.samples.reduce(0) { $0 + $1.value } == expectedOxygen.reduce(0) { $0 + $1.value })

        let sleep = try await driver.fetchAll(.sleep, clock: fixedClock)
        let expectedSleep = dataset.sleep.filter { range.contains($0.day) }
        #expect(sleep.sleep.map(\.start) == expectedSleep.map(\.start))
        #expect(sleep.sleep.map(\.segments) == expectedSleep.map(\.segments))
        #expect(sleep.remarks.isEmpty)
    }

    @Test("Totais do dia vêm junto com a atividade de hoje")
    func todayTotals() async throws {
        let (_, session) = try await openSession()
        let batch = try await QCBandDriver(session: session).fetch(.activity, day: today, clock: fixedClock)
        let total = try #require(batch.totals.first)
        #expect(total.steps == batch.activity.reduce(0) { $0 + $1.steps })
    }

    @Test("Formato sem eco do dia é aprendido com o dia anterior e aplicado a hoje")
    func plainLayoutIsLearned() async throws {
        var content = SimulatedBandContent(today: today)
        // 0h de hoje sem medição: sozinha, a resposta de hoje seria ambígua.
        content.stress = [today: [1: 41, 2: 42], today.adding(days: -1): [0: 30, 1: 31]]
        var faults = SimulatedBandFaults()
        faults.usesPlainSlotLayout = true
        let (_, session) = try await openSession(faults, content: content)
        let batch = try await QCBandDriver(session: session).fetch(.stress, day: today, clock: fixedClock)
        #expect(batch.samples.map(\.minuteOfDay) == [30, 60])
        #expect(batch.samples.map(\.value) == [41, 42])
    }

    @Test("Posições que ainda não aconteceram são descartadas")
    func futureSlots() async throws {
        var content = SimulatedBandContent(today: today)
        content.heartRate = [today: [0: 60, 287: 99]]
        let (_, session) = try await openSession(content: content)
        let batch = try await QCBandDriver(session: session).fetch(.heartRate, day: today, clock: fixedClock)
        #expect(batch.samples.map(\.value) == [60])
    }

    @Test("Abertura de sessão acontece uma vez por conexão, e só quando autorizada")
    func detailedSessionOnce() async throws {
        var faults = SimulatedBandFaults()
        faults.bulkRequiresSession = true
        let (band, session) = try await openSession(faults)
        let driver = QCBandDriver(session: session, opensDetailedSession: true)
        #expect(try await driver.fetchAll(.sleep, clock: fixedClock).sleep.count == 7)
        #expect(try await driver.fetchAll(.oxygenSaturation, clock: fixedClock).samples.isEmpty == false)
        #expect(band.receivedWrites.filter { $0[1] == 0x4A }.count == 1)
    }
}

@Suite("Registro técnico")
struct BandLogTests {
    @Test("Resumo sem dados de saúde omite os bytes sensíveis")
    func redaction() async throws {
        let (_, session) = try await openSession()
        _ = try await session.perform(.heartRateHistory(day: today), collecting: HeartRateHistoryCollector())
        _ = try await session.perform(.battery, collecting: QCBattery.collector)
        let safe = session.log.text(includingHealthData: false)
        let full = session.log.text(includingHealthData: true)
        #expect(safe.contains("bytes omitidos"))
        #expect(!full.contains("bytes omitidos"))
        // A bateria não é dado de saúde e continua visível: 0x4C = 76.
        #expect(safe.contains("03 4C 00"))
        let received = session.log.entries.filter { $0.kind == .received && $0.healthDataStart != nil }
        #expect(!received.isEmpty)
        #expect(received.allSatisfy { !safe.contains(HexText.string($0.bytes ?? [])) })
        // Comando e número do pacote continuam lá, para dar para estudar o formato.
        #expect(safe.contains("[15 02 … 14 bytes omitidos]"))
    }

    @Test("Quadro que falha na verificação mostra só o começo, seja qual for o comando")
    func unverifiedFrames() async throws {
        var faults = SimulatedBandFaults()
        faults.garbledCommands = [0x03]
        let (_, session) = try await openSession(faults)
        await #expect(throws: BandSessionError.self) {
            try await session.perform(.battery, collecting: QCBattery.collector)
        }
        let warning = try #require(session.log.entries.first { $0.kind == .warning && $0.bytes != nil })
        #expect(warning.healthDataStart == QCRedaction.unverifiedPrefix)
        #expect(session.log.text(includingHealthData: false).contains("[03 4C … 14 bytes omitidos]"))
    }

    @Test("Guarda apenas os registros mais recentes")
    func capacity() {
        let log = BandLog(capacity: 3)
        for index in 0..<10 { log.record(.info, "linha \(index)") }
        #expect(log.entries.map(\.text) == ["linha 7", "linha 8", "linha 9"])
        #expect(log.revision == 10)
    }
}
