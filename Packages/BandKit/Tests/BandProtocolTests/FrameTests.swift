import BandCore
import Foundation
import Testing

@testable import BandProtocol

@Suite("Quadros de 16 bytes")
struct FrameTests {
    @Test("Monta o pedido de bateria exatamente como a família espera")
    func batteryRequest() {
        #expect(HexText.string(QCRequest.battery.bytes) == "03 00 00 00 00 00 00 00 00 00 00 00 00 00 00 03")
    }

    @Test("Recusa tamanho errado e soma de verificação errada")
    func validation() {
        #expect(throws: QCFrameError.wrongLength(3)) { try QCFrame(validating: [1, 2, 3]) }
        var bytes = QCRequest.battery.bytes
        bytes[1] = 9
        #expect(throws: QCFrameError.badChecksum(expected: 12, received: 3)) {
            try QCFrame(validating: bytes)
        }
    }

    @Test("Separa o bit de erro do número do comando")
    func errorBit() throws {
        let frame = QCFrame(command: 0x03 | QCFrame.errorFlag)
        #expect(frame.isError)
        #expect(frame.command == 0x03)
        var collector = QCBattery.collector
        guard case .unsupported = collector.consume(.command(frame)) else {
            Issue.record("deveria indicar comando não suportado")
            return
        }
    }

    @Test("Todas as capturas reais têm soma de verificação válida")
    func realChecksums() throws {
        for bytes in H59Capture.activity + H59Capture.heartRate + H59Capture.stress + H59Capture.hrv {
            _ = try QCFrame(validating: bytes)
        }
        _ = try QCFrame(validating: H59Capture.liveHeartRate)
    }

    @Test("BCD")
    func bcd() {
        #expect(UInt8(bcd: 26) == 0x26)
        #expect(UInt8(0x59).decimalFromBCD == 59)
        #expect(UInt8(0x5A).decimalFromBCD == nil)
    }

    @Test("Texto hexadecimal vai e volta")
    func hex() {
        #expect(HexText.bytes("03 40:ff") == [0x03, 0x40, 0xFF])
        #expect(HexText.bytes("0") == nil)
        #expect(HexText.bytes("zz") == nil)
        #expect(HexText.string([0, 171, 16]) == "00 AB 10")
    }
}

@Suite("Quadros longos 0xBC")
struct BulkFrameTests {
    @Test("CRC-16/MODBUS: vetor de referência e pedidos conhecidos")
    func crc() {
        #expect(QCBulkFrame.crc16(Array("123456789".utf8)) == 0x4B37)
        #expect(HexText.string(QCRequest.sleepHistory.bytes) == "BC 27 01 00 FF 00 FF")
        #expect(HexText.string(QCRequest.oxygenHistory.bytes) == "BC 2A 01 00 FF 00 FF")
        #expect(HexText.string(QCBulkFrame(type: 0x2A, body: [0x00]).bytes) == "BC 2A 01 00 BF 40 00")
        #expect(HexText.string(QCBulkFrame(type: 0x27, body: [0xFF, 0x01]).bytes) == "BC 27 02 00 81 80 FF 01")
        #expect(HexText.string(QCBulkFrame(type: 0x30).bytes) == "BC 30 00 00 FF FF")
    }

    @Test("Remonta um quadro entregue byte a byte")
    func byteByByte() {
        let frame = QCBulkFrame(type: 0x27, body: (0..<120).map { UInt8($0) })
        var assembler = QCBulkAssembler()
        var events: [QCBulkAssembler.Event] = []
        for byte in frame.bytes { events += assembler.append([byte]) }
        #expect(events == [.frame(frame)])
        #expect(assembler.pendingByteCount == 0)
    }

    @Test("Dois quadros na mesma notificação, com lixo antes")
    func twoFramesWithNoise() {
        let first = QCBulkFrame(type: 0x3E, body: [0x01])
        let second = QCBulkFrame(type: 0x27, body: [0x00])
        var assembler = QCBulkAssembler()
        let events = assembler.append([0x00, 0x11] + first.bytes + second.bytes)
        #expect(events == [.skipped(count: 2), .frame(first), .frame(second)])
    }

    @Test("Corpo corrompido é descartado e o próximo quadro é lido normalmente")
    func corrupted() {
        var bad = QCBulkFrame(type: 0x2A, body: [1, 2, 3]).bytes
        bad[7] ^= 0xFF
        let good = QCBulkFrame(type: 0x27, body: [9])
        var assembler = QCBulkAssembler()
        let events = assembler.append(bad + good.bytes)
        #expect(events.count == 2)
        guard case .corrupted(type: 0x2A, _, _) = events[0] else {
            Issue.record("deveria acusar corrupção")
            return
        }
        #expect(events[1] == .frame(good))
    }

    @Test("Tamanho absurdo não trava a remontagem")
    func absurdLength() {
        let good = QCBulkFrame(type: 0x27, body: [9])
        var assembler = QCBulkAssembler()
        let events = assembler.append([0xBC, 0x27, 0xFF, 0xFF, 0, 0] + good.bytes)
        #expect(events.last == .frame(good))
    }

    @Test("Bytes aleatórios nunca derrubam a remontagem")
    func fuzz() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<500 {
            var assembler = QCBulkAssembler()
            for _ in 0..<20 {
                let count = Int.random(in: 0...40, using: &generator)
                let chunk = (0..<count).map { _ in
                    Bool.random(using: &generator) ? UInt8.random(in: 0...255, using: &generator) : 0xBC
                }
                for case .frame(let frame) in assembler.append(chunk) {
                    _ = QCNight.decode(frame.body)
                    _ = QCOxygenDay.decode(frame.body)
                }
            }
        }
    }
}

@Suite("Separação entre estrutura e medições")
struct RedactionTests {
    private func start(_ command: UInt8, _ payload: [UInt8]) -> Int? {
        QCRedaction.firstHealthByte(in: QCFrame(command: command, payload: payload).bytes, channel: .command)
    }

    @Test("Bateria, configurações e cabeçalhos não trazem medições")
    func structural() {
        #expect(start(0x03, [76, 0]) == nil)
        #expect(start(0x16, [1, 1, 5]) == nil)
        #expect(start(0x15, [0, 24, 5]) == nil)
        #expect(start(0x39, [0xFF]) == nil)
        #expect(start(0x43, [0xF0, 12, 1]) == nil)
        #expect(start(0x73, [0x0C, 76, 0]) == nil)
        #expect(QCRedaction.firstHealthByte(in: QCBulkFrame(type: 0x4A, body: [0]).bytes, channel: .bulk) == nil)
    }

    @Test("Nos quadros com medições, só a parte estrutural é liberada")
    func measurements() {
        #expect(start(0x15, [1, 0, 0, 0, 0, 61]) == 6)
        #expect(start(0x15, [2, 61]) == 2)
        #expect(start(0x37, [1, 1, 30]) == 2)
        #expect(start(0x43, [0x26, 0x12, 0x30, 40]) == 4)
        #expect(start(0x48, [0, 30, 1]) == 1)
        #expect(start(0x69, [1, 0, 72]) == 3)
        #expect(start(0x73, [0x12, 1, 2]) == 2)
        #expect(start(0x44, [9, 9]) == 2)
        #expect(start(0x39 | QCFrame.errorFlag, [0xEE]) == 3)
        #expect(QCRedaction.firstHealthByte(in: QCBulkFrame(type: 0x27, body: [1, 2, 3]).bytes, channel: .bulk) == 4)
    }

    @Test("Resposta curta ou fora de padrão nunca libera mais do que tem")
    func malformed() {
        #expect(QCRedaction.firstHealthByte(in: [], channel: .command) == nil)
        #expect(QCRedaction.firstHealthByte(in: [0xBC, 0x27, 1], channel: .bulk) == 3)
        #expect(QCRedaction.firstHealthByte(in: [0x15, 0x02, 0x40], channel: .command) == 2)
        #expect(QCRedaction.firstHealthByte(in: [0x69, 0x01], channel: .command) == 2)
    }
}

@Suite("Pedidos e trava de segurança")
struct RequestSafetyTests {
    static let readOnly: [QCRequest] = [
        .battery, .todaySummary, .heartRateSchedule, .oxygenSchedule, .stressSchedule,
        .hrvSchedule, .oxygenHistory, .sleepHistory, .stressHistory(daysAgo: 1), .hrvHistory(daysAgo: 6),
        .activityHistory(daysAgo: 0), .heartRateHistory(day: LocalDay(year: 2026, month: 11, day: 24)!),
    ]

    @Test("Consultas são classificadas como somente leitura e passam na trava")
    func readOnlyRequests() throws {
        for request in Self.readOnly {
            #expect(request.safety == .readOnly)
            #expect(!request.safety.requiresConsent)
            try QCWriteGuard.validate(request.bytes, channel: request.channel)
        }
    }

    @Test("O que altera a pulseira exige autorização")
    func configurationRequests() throws {
        let zone = TimeZone(identifier: "America/Sao_Paulo")!
        let requests = [QCRequest.setClock(Date(), timeZone: zone)] + QCRequest.openBulkSession(alias: "app")
        for request in requests {
            #expect(request.safety.requiresConsent)
            try QCWriteGuard.validate(request.bytes, channel: request.channel)
        }
    }

    @Test("Comandos perigosos são recusados")
    func forbiddenCommands() {
        // Redefinição de fábrica, desligar/reiniciar, OTA e outros que o app nunca deve enviar.
        for opcode: UInt8 in [0xFF, 0x08, 0x02, 0x0A, 0x21, 0x25, 0x72, 0xC0] {
            let bytes = QCFrame(command: opcode, payload: [0x66, 0x66]).bytes
            #expect(throws: QCWriteGuard.Violation.notAllowed(channel: .command, opcode: opcode)) {
                try QCWriteGuard.validate(bytes, channel: .command)
            }
        }
        for type: UInt8 in [0x01, 0x02, 0x03, 0x31, 0x32, 0x33] {
            #expect(throws: QCWriteGuard.Violation.notAllowed(channel: .bulk, opcode: type)) {
                try QCWriteGuard.validate(QCBulkFrame(type: type).bytes, channel: .bulk)
            }
        }
    }

    @Test("A variante de gravação das configurações é bloqueada")
    func settingsWriteIsBlocked() {
        for opcode: UInt8 in [0x16, 0x2C, 0x36, 0x38] {
            let bytes = QCFrame(command: opcode, payload: [0x02, 0x01, 0x05]).bytes
            #expect(throws: QCWriteGuard.Violation.writeVariantBlocked(opcode: opcode)) {
                try QCWriteGuard.validate(bytes, channel: .command)
            }
        }
    }

    @Test("Localizar só passa com o conteúdo conhecido")
    func findDevicePayload() throws {
        try QCWriteGuard.validate(QCRequest.findDevice.bytes, channel: .command)
        #expect(throws: QCWriteGuard.Violation.writeVariantBlocked(opcode: 0x50)) {
            try QCWriteGuard.validate(QCFrame(command: 0x50, payload: [0x01]).bytes, channel: .command)
        }
    }

    @Test("Bytes malformados são recusados")
    func malformed() {
        #expect(throws: QCWriteGuard.Violation.malformed) {
            try QCWriteGuard.validate([0x03, 0x00], channel: .command)
        }
        #expect(throws: QCWriteGuard.Violation.malformed) {
            try QCWriteGuard.validate([0xBC, 0x27, 0x05, 0x00, 0, 0, 1], channel: .bulk)
        }
    }

    @Test("Acerto de relógio em BCD, no horário local")
    func setClock() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let newYear = Date(timeIntervalSince1970: 1_704_067_200)  // 2024-01-01 00:00:00 UTC
        #expect(
            HexText.string(QCRequest.setClock(newYear, timeZone: utc).bytes)
                == "01 24 01 01 00 00 00 01 00 00 00 00 00 00 00 28")
        let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
        #expect(
            HexText.string(QCRequest.setClock(newYear, timeZone: saoPaulo).bytes.prefix(7))
                == "01 23 12 31 21 00 00")
    }

    @Test("Pedido de frequência cardíaca leva a meia-noite local escrita como UTC")
    func heartRateRequest() {
        let day = LocalDay(year: 2026, month: 11, day: 24)!
        // Mesmo carimbo que a pulseira real devolveu na captura: 80 D3 04 6B.
        #expect(Array(QCRequest.heartRateHistory(day: day).bytes[1...4]) == [128, 211, 4, 107])
    }
}
