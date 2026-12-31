import Foundation

// "QC" vem de QC Wireless, fabricante do SDK usado pelo QWatch Pro. A mesma família de
// protocolo aparece em pulseiras e anéis de várias marcas. Fatos, fontes e nível de
// confirmação de cada campo estão em docs/BLE_PROTOCOL.md.

public enum QCFrameError: Error, Equatable, Sendable {
    case wrongLength(Int)
    case badChecksum(expected: UInt8, received: UInt8)
}

/// Quadro fixo de 16 bytes do canal de comandos:
/// `[comando][14 bytes de conteúdo][soma dos 15 primeiros, módulo 256]`.
public struct QCFrame: Hashable, Sendable {
    public static let length = 16
    public static let payloadLength = 14
    /// Bit que a pulseira liga no comando para dizer "erro" ou "não suportado".
    public static let errorFlag: UInt8 = 0x80

    /// Sempre 16 bytes.
    public let bytes: [UInt8]

    public init(command: UInt8, payload: [UInt8] = []) {
        precondition(payload.count <= Self.payloadLength, "Conteúdo maior que 14 bytes")
        var bytes = [command] + payload
        bytes += [UInt8](repeating: 0, count: Self.length - 1 - bytes.count)
        bytes.append(Self.checksum(of: bytes))
        self.bytes = bytes
    }

    /// Valida tamanho e soma de verificação de um quadro recebido.
    public init(validating data: some Collection<UInt8>) throws(QCFrameError) {
        let bytes = Array(data)
        guard bytes.count == Self.length else { throw .wrongLength(bytes.count) }
        let expected = Self.checksum(of: bytes.dropLast())
        guard expected == bytes[15] else {
            throw .badChecksum(expected: expected, received: bytes[15])
        }
        self.bytes = bytes
    }

    /// Comando a que o quadro se refere, já sem o bit de erro.
    public var command: UInt8 { bytes[0] & ~Self.errorFlag }
    public var isError: Bool { bytes[0] & Self.errorFlag != 0 }
    /// Segundo byte: em respostas de várias partes é o índice do pacote.
    public var index: UInt8 { bytes[1] }

    public subscript(position: Int) -> UInt8 { bytes[position] }

    static func checksum(of bytes: some Sequence<UInt8>) -> UInt8 {
        bytes.reduce(0) { $0 &+ $1 }
    }
}

// MARK: - Quadros longos (0xBC)

/// Quadro de tamanho variável do segundo canal:
/// `[0xBC][tipo][tamanho u16][CRC-16/MODBUS do corpo u16][corpo]`, em little-endian.
public struct QCBulkFrame: Hashable, Sendable {
    public static let magic: UInt8 = 0xBC
    public static let headerLength = 6
    /// Limite de sanidade para não reservar memória por causa de um byte corrompido.
    public static let maximumBodyLength = 16 * 1024

    public let type: UInt8
    public let body: [UInt8]

    public init(type: UInt8, body: [UInt8] = []) {
        self.type = type
        self.body = body
    }

    public var bytes: [UInt8] {
        // Corpo vazio leva CRC FF FF, que é o valor inicial do algoritmo.
        let crc = Self.crc16(body)
        return [
            Self.magic, type,
            UInt8(truncatingIfNeeded: body.count), UInt8(truncatingIfNeeded: body.count >> 8),
            UInt8(truncatingIfNeeded: crc), UInt8(truncatingIfNeeded: crc >> 8),
        ] + body
    }

    /// CRC-16/MODBUS: valor inicial 0xFFFF, polinômio refletido 0xA001.
    public static func crc16(_ bytes: some Sequence<UInt8>) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 1 ? (crc >> 1) ^ 0xA001 : crc >> 1
            }
        }
        return crc
    }
}

/// Remonta quadros longos a partir de notificações fragmentadas.
///
/// O iOS entrega cada notificação em um pedaço; um quadro de sono pode ocupar vários.
/// Também aceita dois quadros na mesma notificação e ignora lixo antes do byte mágico.
public struct QCBulkAssembler: Sendable {
    public enum Event: Hashable, Sendable {
        case frame(QCBulkFrame)
        /// O corpo chegou, mas a verificação falhou. O quadro é descartado.
        case corrupted(type: UInt8, expected: UInt16, received: UInt16)
        /// Bytes fora de qualquer quadro.
        case skipped(count: Int)
    }

    private var buffer: [UInt8] = []

    public init() {}

    public var pendingByteCount: Int { buffer.count }

    public mutating func reset() { buffer.removeAll(keepingCapacity: true) }

    public mutating func append(_ data: some Collection<UInt8>) -> [Event] {
        buffer.append(contentsOf: data)
        var events: [Event] = []

        while let start = buffer.firstIndex(of: QCBulkFrame.magic) {
            if start > 0 {
                events.append(.skipped(count: start))
                buffer.removeFirst(start)
            }
            guard buffer.count >= QCBulkFrame.headerLength else { return events }

            let length = Int(buffer.u16le(at: 2))
            guard length <= QCBulkFrame.maximumBodyLength else {
                // Tamanho absurdo: o 0xBC era um byte qualquer, não o início de um quadro.
                events.append(.skipped(count: 1))
                buffer.removeFirst()
                continue
            }
            let total = QCBulkFrame.headerLength + length
            guard buffer.count >= total else { return events }

            let type = buffer[1]
            let body = Array(buffer[QCBulkFrame.headerLength..<total])
            let received = buffer.u16le(at: 4)
            let expected = QCBulkFrame.crc16(body)
            buffer.removeFirst(total)

            // Respostas sem corpo já foram vistas com CRC arbitrário; não há o que verificar.
            if body.isEmpty || expected == received {
                events.append(.frame(QCBulkFrame(type: type, body: body)))
            } else {
                events.append(.corrupted(type: type, expected: expected, received: received))
            }
        }
        if !buffer.isEmpty {
            events.append(.skipped(count: buffer.count))
            buffer.removeAll(keepingCapacity: true)
        }
        return events
    }
}

/// Qualquer mensagem completa vinda da pulseira.
public enum QCMessage: Hashable, Sendable {
    case command(QCFrame)
    case bulk(QCBulkFrame)
}

// MARK: - Leitura de inteiros

extension Array where Element == UInt8 {
    func u16le(at offset: Int) -> UInt16 {
        UInt16(self[offset]) | UInt16(self[offset + 1]) << 8
    }

    func u32le(at offset: Int) -> UInt32 {
        UInt32(u16le(at: offset)) | UInt32(u16le(at: offset + 2)) << 16
    }

    func u24be(at offset: Int) -> Int {
        Int(self[offset]) << 16 | Int(self[offset + 1]) << 8 | Int(self[offset + 2])
    }
}

extension UInt8 {
    /// Converte 0…99 para BCD (ex.: 26 → 0x26).
    init(bcd value: Int) {
        precondition((0...99).contains(value))
        self = UInt8(value / 10 * 16 + value % 10)
    }

    /// Valor decimal de um byte em BCD, ou `nil` se algum dígito for inválido.
    var decimalFromBCD: Int? {
        let high = Int(self >> 4)
        let low = Int(self & 0x0F)
        return high < 10 && low < 10 ? high * 10 + low : nil
    }
}

public enum HexText {
    public static func string(_ bytes: some Sequence<UInt8>, separator: String = " ") -> String {
        bytes.map { byte in
            let text = String(byte, radix: 16, uppercase: true)
            return text.count == 1 ? "0" + text : text
        }.joined(separator: separator)
    }

    /// Aceita `"03 40"`, `"0340"` ou `"03:40"`.
    public static func bytes(_ text: String) -> [UInt8]? {
        let digits = text.filter { !$0.isWhitespace && $0 != ":" && $0 != "-" }
        guard digits.count.isMultiple(of: 2) else { return nil }
        var result: [UInt8] = []
        var iterator = digits.makeIterator()
        while let high = iterator.next(), let low = iterator.next() {
            guard let value = UInt8(String([high, low]), radix: 16) else { return nil }
            result.append(value)
        }
        return result
    }
}
