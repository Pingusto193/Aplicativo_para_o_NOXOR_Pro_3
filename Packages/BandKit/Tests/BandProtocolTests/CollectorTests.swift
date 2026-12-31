import BandCore
import Foundation
import Testing

@testable import BandProtocol

@Suite("Respostas simples")
struct SimpleResponseTests {
    @Test("Bateria")
    func battery() throws {
        let frame = try QCFrame(validating: HexText.bytes("03 40 00 00 00 00 00 00 00 00 00 00 00 00 00 43")!)
        #expect(QCBattery(frame)?.level == 64)
        #expect(QCBattery(frame)?.isCharging == false)
        #expect(QCBattery(QCFrame(command: 0x03, payload: [87, 1]))?.isCharging == true)
        #expect(QCBattery(QCFrame(command: 0x03, payload: [200])) == nil)
    }

    @Test("Recursos declarados por uma HK50 real")
    func capabilities() throws {
        let frame = try QCFrame(validating: HexText.bytes(HK50Capture.capabilities)!)
        let caps = try #require(QCCapabilities(frame))
        #expect(caps.oxygenSaturation && caps.detailedSleep && caps.stress && caps.heartRateVariability)
        #expect(!caps.temperature && !caps.bloodPressure)
    }

    @Test("Configuração da medição automática")
    func schedule() throws {
        let frame = try QCFrame(validating: HexText.bytes(HK50Capture.heartRateSchedule)!)
        let schedule = QCSchedule.collector(command: 0x16)
        #expect(type(of: schedule).collect([.command(frame)], with: schedule) == QCSchedule(isEnabled: true, intervalMinutes: 10))
        let off = QCSchedule.collector(command: 0x38)
        #expect(
            type(of: off).collect([.command(QCFrame(command: 0x38, payload: [1, 0]))], with: off)
                == QCSchedule(isEnabled: false, intervalMinutes: nil))
    }

    @Test("Totais do dia em 24 bits, big-endian")
    func todaySummary() throws {
        let frame = QCFrame(command: 0x48, payload: [0x00, 0x1F, 0x40, 0, 0, 0, 0x03, 0xD0, 0x90, 0x00, 0x16, 0xA8, 0, 0])
        let summary = try #require(QCTodaySummary(frame))
        #expect(summary.steps == 8_000)
        #expect(summary.kilocalories == 250)
        #expect(summary.distanceMeters == 5_800)
    }
}

@Suite("Atividade (0x43)")
struct ActivityCollectorTests {
    @Test("Captura real: 2.252 passos e 1.632 m em registros de uma hora")
    func realCapture() throws {
        let history = try #require(
            ActivityHistoryCollector.collect(try commands(H59Capture.activity), with: .init()))
        #expect(history.isComplete)
        #expect(history.records.count == 8)
        #expect(history.records.reduce(0) { $0 + $1.steps } == 2_252)
        #expect(history.records.reduce(0) { $0 + $1.distanceMeters } == 1_632)
        #expect(history.records.allSatisfy { $0.day == LocalDay(year: 2026, month: 11, day: 24) })
        #expect(history.inferredRecordMinutes == 60)
        // 874 passos às 10h: 26,14 kcal, coerente com cerca de 30 kcal por mil passos.
        let busiest = try #require(history.records.max { $0.steps < $1.steps })
        #expect(busiest.quarter == 40)
        #expect(busiest.kilocalories == 26.14)
    }

    @Test("Só termina quando todos os pacotes chegaram, em qualquer ordem")
    func outOfOrder() throws {
        var collector = ActivityHistoryCollector()
        let frames = try commands([H59Capture.activity[0]] + H59Capture.activity.dropFirst().reversed())
        for frame in frames.dropLast() {
            guard case .pending = collector.consume(frame) else {
                Issue.record("terminou cedo demais")
                return
            }
        }
        guard case .finished(let history) = collector.consume(frames.last!) else {
            Issue.record("não terminou")
            return
        }
        #expect(history.records.map(\.quarter) == [4, 28, 32, 36, 40, 44, 48, 52])
    }

    @Test("Resposta interrompida devolve o que chegou, marcada como incompleta")
    func interrupted() throws {
        let history = try #require(
            ActivityHistoryCollector.collect(
                try commands(Array(H59Capture.activity.prefix(4))), with: .init()))
        #expect(!history.isComplete)
        #expect(history.records.count == 3)
    }

    @Test("Dia sem dados")
    func noData() throws {
        let history = try #require(
            ActivityHistoryCollector.collect([.command(QCFrame(command: 0x43, payload: [0xFF]))], with: .init()))
        #expect(history.isComplete && history.records.isEmpty)
    }

    @Test("Registro com data impossível é ignorado sem derrubar os demais")
    func invalidDate() throws {
        let bad = QCFrame(command: 0x43, payload: [0x26, 0x13, 0x40, 4, 0, 2, 1, 0, 1, 0, 1, 0])
        let good = QCFrame(command: 0x43, payload: [0x26, 0x12, 0x30, 5, 1, 2, 1, 0, 9, 0, 1, 0])
        let history = try #require(
            ActivityHistoryCollector.collect([.command(bad), .command(good)], with: .init()))
        #expect(history.isComplete)
        #expect(history.records.map(\.steps) == [9])
        #expect(history.inferredRecordMinutes == 15)
    }
}

@Suite("Frequência cardíaca (0x15)")
struct HeartRateCollectorTests {
    @Test("Captura real: uma medição a cada 30 minutos na grade de 5 minutos")
    func realCapture() throws {
        let timeline = try #require(
            HeartRateHistoryCollector.collect(try commands(H59Capture.heartRate), with: .init()))
        #expect(!timeline.isComplete)  // a captura publicada não traz todos os pacotes
        #expect(timeline.reportedDay == LocalDay(year: 2026, month: 11, day: 24))
        #expect(timeline.points.map(\.value) == [75, 81, 86, 64, 51, 64, 69, 62, 65, 57])
        #expect(timeline.points.map(\.minute) == [30, 60, 90, 120, 150, 180, 210, 240, 270, 300])
    }

    static func fullDay(day: LocalDay, interval: UInt8 = 5) -> [QCMessage] {
        let slots = 1_440 / Int(interval)
        let packets = 1 + Int((Double(slots - 9) / 13).rounded(.up))
        var frames = [QCFrame(command: 0x15, payload: [0, UInt8(packets + 1), interval])]
        var values = (0..<(9 + (packets - 1) * 13)).map { UInt8(50 + $0 % 100) }
        let stamp = UInt32(day.daysSinceEpoch * 86_400)
        frames.append(
            QCFrame(
                command: 0x15,
                payload: [1] + (0..<4).map { UInt8(truncatingIfNeeded: stamp >> ($0 * 8)) } + values.prefix(9)))
        values.removeFirst(9)
        for index in 2...packets {
            frames.append(QCFrame(command: 0x15, payload: [UInt8(index)] + values.prefix(13)))
            values.removeFirst(13)
        }
        return frames.map { .command($0) }
    }

    @Test("Dia completo: 288 posições, sem passar da meia-noite seguinte")
    func fullDay() throws {
        let day = LocalDay(year: 2026, month: 12, day: 30)!
        let timeline = try #require(
            HeartRateHistoryCollector.collect(Self.fullDay(day: day), with: .init()))
        #expect(timeline.isComplete)
        #expect(timeline.points.count == 288)
        #expect(timeline.points.last?.minute == 1_435)
    }

    @Test("Pacote perdido deixa uma lacuna, sem deslocar o resto do dia")
    func missingPacket() throws {
        let day = LocalDay(year: 2026, month: 12, day: 30)!
        var messages = Self.fullDay(day: day)
        messages.remove(at: 3)
        let timeline = try #require(HeartRateHistoryCollector.collect(messages, with: .init()))
        #expect(!timeline.isComplete)
        #expect(timeline.points.count == 288 - 13)
        #expect(timeline.points.last?.minute == 1_435)
    }

    @Test("Intervalo vem do cabeçalho")
    func customInterval() throws {
        let day = LocalDay(year: 2026, month: 12, day: 30)!
        let timeline = try #require(
            HeartRateHistoryCollector.collect(Self.fullDay(day: day, interval: 10), with: .init()))
        #expect(timeline.intervalMinutes == 10)
        #expect(timeline.points.count == 144)
    }

    @Test("Sem dados e comando não suportado")
    func emptyAndUnsupported() throws {
        let empty = HeartRateHistoryCollector.collect(
            [.command(QCFrame(command: 0x15, payload: [0xFF]))], with: .init())
        #expect(empty?.points.isEmpty == true)
        var collector = HeartRateHistoryCollector()
        guard case .unsupported = collector.consume(.command(QCFrame(command: 0x95))) else {
            Issue.record("deveria ser não suportado")
            return
        }
    }
}

@Suite("Estresse e HRV (0x37 e 0x39)")
struct SlotCollectorTests {
    @Test("Captura real de HRV cai exatamente nas horas cheias")
    func realHRV() throws {
        let timeline = try #require(
            SlotHistoryCollector.collect(try commands(H59Capture.hrv), with: .hrv(daysAgo: 0)))
        #expect(timeline.points.map(\.value) == [47, 31, 47, 37, 39, 43, 42, 47, 49, 49, 41, 50, 33])
        #expect(timeline.points.map(\.minute) == (1...13).map { $0 * 60 })
    }

    @Test("Captura real de estresse: contínua a cada 30 minutos")
    func realStress() throws {
        let timeline = try #require(
            SlotHistoryCollector.collect(try commands(H59Capture.stress), with: .stress(daysAgo: 0)))
        #expect(timeline.points.first == QCTimelinePoint(minute: 30, value: 25))
        #expect(timeline.points.map(\.minute) == Array(stride(from: 30, through: 13 * 60 + 30, by: 30)))
        #expect(timeline.points.last?.value == 49)
    }

    @Test("Descobre o formato pela resposta de um dia anterior")
    func layoutInference() throws {
        // Com eco do dia pedido: 0h é o terceiro byte.
        let echoed = try #require(
            SlotHistoryCollector.collect(
                [.command(QCFrame(command: 0x39, payload: [1, 3, 40, 41]))], with: .hrv(daysAgo: 3)))
        #expect(echoed.points == [.init(minute: 0, value: 40), .init(minute: 30, value: 41)])
        // Sem eco: o segundo byte já é o valor de 0h.
        let plain = try #require(
            SlotHistoryCollector.collect(
                [.command(QCFrame(command: 0x39, payload: [1, 38, 40, 41]))], with: .hrv(daysAgo: 3)))
        #expect(plain.points.first == .init(minute: 0, value: 38))
        #expect(plain.points.count == 3)
    }

    @Test("Estresse não aceita quadros de HRV")
    func ignoresOtherCommand() throws {
        var collector = SlotHistoryCollector.stress(daysAgo: 0)
        guard case .ignored = collector.consume(try command(H59Capture.hrv[1])) else {
            Issue.record("deveria ignorar")
            return
        }
    }
}

@Suite("SpO₂ e sono (canal longo)")
struct BulkCollectorTests {
    /// Valores conferidos pelo projeto OpenH59 contra o aplicativo oficial, das 7h às 16h.
    static let verifiedMaxima = [99, 97, 97, 97, 96, 99, 99, 98, 99, 98]

    static func oxygenBody(daysAgo: UInt8) -> [UInt8] {
        var body: [UInt8] = [daysAgo] + [UInt8](repeating: 0, count: 48)
        for (index, value) in verifiedMaxima.enumerated() {
            body[1 + (7 + index) * 2] = UInt8(value - 2)
            body[2 + (7 + index) * 2] = UInt8(value)
        }
        return body
    }

    @Test("SpO₂: dois dias no mesmo quadro")
    func oxygen() throws {
        let frame = QCBulkFrame(type: 0x2A, body: Self.oxygenBody(daysAgo: 1) + Self.oxygenBody(daysAgo: 0))
        let days = try #require(BulkCollector<[QCOxygenDay]>.collect([.bulk(frame)], with: .oxygen))
        #expect(days.map(\.daysAgo) == [1, 0])
        #expect(days[0].hours.map(\.maximum) == Self.verifiedMaxima)
        #expect(days[0].hours.first?.hour == 7)
        #expect(days[0].hours.first?.minimum == 97)
    }

    @Test("SpO₂: bloco incompleto é descartado")
    func truncatedOxygen() {
        #expect(QCOxygenDay.decode(Array(Self.oxygenBody(daysAgo: 0).dropLast())).isEmpty)
        #expect(QCOxygenDay.decode([]).isEmpty)
    }

    /// Noite de 14/06/2026 conferida pelo OpenH59 contra o aplicativo oficial:
    /// leve 352, profundo 90, REM 63, acordado 2; início às 00:41.
    static let verifiedNight: [UInt8] = {
        let blocks: [UInt8] = [2, 120, 3, 60, 4, 30, 5, 2, 2, 200, 3, 30, 4, 33, 2, 32]
        let start: UInt16 = 41
        let end: UInt16 = 41 + 507
        return [UInt8(4 + blocks.count), UInt8(start & 0xFF), UInt8(start >> 8), UInt8(end & 0xFF), UInt8(end >> 8)]
            + blocks
    }()

    @Test("Sono: totais e início da noite de referência")
    func sleep() throws {
        let frame = QCBulkFrame(type: 0x27, body: [1, 0] + Self.verifiedNight)
        let nights = try #require(BulkCollector<[QCNight]>.collect([.bulk(frame)], with: .sleep))
        let night = try #require(nights.first)
        func total(_ stage: SleepStage) -> Int {
            night.blocks.filter { $0.stage == stage }.reduce(0) { $0 + $1.minutes }
        }
        #expect(total(.light) == 352 && total(.deep) == 90 && total(.rem) == 63 && total(.awake) == 2)
        #expect(night.startMinute == 41)
        #expect(night.unexplainedMinutes == 0)
    }

    @Test("Sono: adormecer antes da meia-noite vira minuto negativo")
    func crossesMidnight() {
        // 23h10 (1390) → 6h50 (410): 460 minutos.
        let body: [UInt8] = [1, 2, 8, 0x6E, 0x05, 0x9A, 0x01, 2, 230, 3, 230]
        let nights = QCNight.decode(body)
        #expect(nights == [
            QCNight(
                daysAgo: 2, startMinute: -50, endMinute: 410,
                blocks: [.init(stage: .light, minutes: 230), .init(stage: .deep, minutes: 230)])
        ])
    }

    @Test("Sono: várias noites, código desconhecido e registro truncado")
    func robustness() {
        let unknown: [UInt8] = [1, 6, 0, 0, 10, 0, 9, 10]
        let nights = QCNight.decode([3, 0] + Self.verifiedNight + unknown + [2, 200, 1])
        #expect(nights.count == 2)
        #expect(nights[1].blocks == [.init(stage: nil, minutes: 10)])
        #expect(QCNight.decode([]).isEmpty)
        #expect(QCNight.decode([0]).isEmpty)
        #expect(QCNight.decode([5, 0]).isEmpty)
    }
}

@Suite("Medição ao vivo e avisos")
struct LiveTests {
    @Test("Captura real: intervalo entre batimentos quando o valor vem zerado")
    func beatInterval() throws {
        let frame = try QCFrame(validating: H59Capture.liveHeartRate)
        let reading = try #require(QCLiveReading(frame))
        #expect(reading.value == nil)
        #expect(reading.beatInterval == 952)
    }

    @Test("Pacote de histórico não é confundido com batimento")
    func historyIsNotLive() throws {
        #expect(QCLiveReading(try QCFrame(validating: H59Capture.heartRate[0])) == nil)
    }

    @Test("Pulseira fora do pulso")
    func notWorn() {
        let reading = QCLiveReading(QCFrame(command: 0x69, payload: [1, 1, 0]))
        #expect(reading?.status == .notWorn)
        #expect(reading?.value == nil)
    }

    @Test("Estimador: espera batimentos suficientes, ignora repetição e valor aberrante")
    func estimator() {
        func reading(_ interval: UInt16) -> QCLiveReading {
            QCLiveReading(
                QCFrame(
                    command: 0x69,
                    payload: [1, 0, 0, 0, 0, UInt8(interval & 0xFF), UInt8(interval >> 8)]))!
        }
        var estimator = LiveHeartRateEstimator()
        #expect(estimator.observe(reading(1_000)) == nil)
        #expect(estimator.observe(reading(1_000)) == nil)  // repetição não conta
        #expect(estimator.observe(reading(980)) == nil)
        #expect(estimator.observe(reading(1_020)) == 60)
        #expect(estimator.observe(reading(410)) == 61)  // mediana segura o valor aberrante
        #expect(estimator.observe(reading(100)) == nil)  // fora da faixa: descartado
        let direct = QCLiveReading(QCFrame(command: 0x69, payload: [1, 0, 78]))!
        #expect(estimator.observe(direct) == 78)
    }

    @Test("Avisos espontâneos")
    func notices() {
        #expect(QCNotice(QCFrame(command: 0x73, payload: [12, 49, 0])) == .battery(level: 49, isCharging: false))
        #expect(QCNotice(QCFrame(command: 0x73, payload: [1])) == .newHeartRateData)
        #expect(QCNotice(QCFrame(command: 0x73, payload: [43])) == .other(type: 43))
        #expect(QCNotice(QCFrame(command: 0x03)) == nil)
        let activity = QCNotice(
            QCFrame(command: 0x73, payload: [0x12, 0, 0x04, 0xD2, 0, 0x7D, 0, 0, 0x03, 0x20]))
        #expect(activity == .liveActivity(steps: 1_234, kilocalories: 32, distanceMeters: 800))
    }
}
