import BandCore
import Foundation

/// Mínima e máxima de SpO₂ em uma hora do dia.
public struct QCOxygenHour: Hashable, Sendable {
    public let hour: Int
    public let minimum: Int
    public let maximum: Int

    public init(hour: Int, minimum: Int, maximum: Int) {
        self.hour = hour
        self.minimum = minimum
        self.maximum = maximum
    }
}

public struct QCOxygenDay: Hashable, Sendable {
    public let daysAgo: Int
    public let hours: [QCOxygenHour]

    public init(daysAgo: Int, hours: [QCOxygenHour]) {
        self.daysAgo = daysAgo
        self.hours = hours
    }

    static let recordLength = 49

    /// Corpo: um ou mais blocos de 49 bytes, `[dias atrás]` + 24 pares `(mínimo, máximo)`.
    static func decode(_ body: [UInt8]) -> [QCOxygenDay] {
        stride(from: 0, through: body.count - recordLength, by: recordLength).map { start in
            let hours = (0..<24).compactMap { hour -> QCOxygenHour? in
                let low = Int(body[start + 1 + hour * 2])
                let high = Int(body[start + 2 + hour * 2])
                guard high > 0 else { return nil }
                return QCOxygenHour(hour: hour, minimum: low > 0 ? low : high, maximum: high)
            }
            return QCOxygenDay(daysAgo: Int(body[start]), hours: hours)
        }
    }
}

public struct QCSleepBlock: Hashable, Sendable {
    /// `nil` quando a pulseira usa um código que o app ainda não conhece.
    public let stage: SleepStage?
    public let minutes: Int

    public init(stage: SleepStage?, minutes: Int) {
        self.stage = stage
        self.minutes = minutes
    }
}

/// Uma noite, em minutos relativos à meia-noite do dia em que a pessoa acordou.
public struct QCNight: Hashable, Sendable {
    public let daysAgo: Int
    /// Negativo quando a pessoa adormeceu antes da meia-noite.
    public let startMinute: Int
    public let endMinute: Int
    public let blocks: [QCSleepBlock]

    public init(daysAgo: Int, startMinute: Int, endMinute: Int, blocks: [QCSleepBlock]) {
        self.daysAgo = daysAgo
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.blocks = blocks
    }

    /// Diferença entre a duração declarada e a soma dos blocos. Zero em uma resposta coerente.
    public var unexplainedMinutes: Int {
        (endMinute - startMinute) - blocks.reduce(0) { $0 + $1.minutes }
    }

    static func stage(for code: UInt8) -> SleepStage? {
        switch code {
        case 2: .light
        case 3: .deep
        case 4: .rem
        case 5: .awake
        default: nil
        }
    }

    /// Corpo: `[noites]`, e para cada uma `[dias atrás][bytes][início u16][fim u16][(estágio, minutos)…]`.
    /// "bytes" conta tudo o que vem depois dele. Um registro truncado encerra a leitura.
    static func decode(_ body: [UInt8]) -> [QCNight] {
        guard let count = body.first else { return [] }
        var nights: [QCNight] = []
        var cursor = 1
        for _ in 0..<Int(count) {
            guard cursor + 2 <= body.count else { break }
            let daysAgo = Int(body[cursor])
            let length = Int(body[cursor + 1])
            let recordStart = cursor + 2
            let recordEnd = recordStart + length
            guard length >= 4, recordEnd <= body.count else { break }

            let start = Int(body.u16le(at: recordStart))
            let end = Int(body.u16le(at: recordStart + 2))
            var blocks: [QCSleepBlock] = []
            var position = recordStart + 4
            while position + 1 < recordEnd {
                let minutes = Int(body[position + 1])
                if minutes > 0 {
                    blocks.append(QCSleepBlock(stage: stage(for: body[position]), minutes: minutes))
                }
                position += 2
            }
            if start < 1_440 * 2, end < 1_440 * 2 {
                nights.append(
                    QCNight(
                        daysAgo: daysAgo, startMinute: start > end ? start - 1_440 : start,
                        endMinute: end, blocks: blocks))
            }
            cursor = recordEnd
        }
        return nights
    }
}

/// Coletor para respostas do canal longo: termina no primeiro quadro do tipo esperado.
public struct BulkCollector<Output: Sendable>: ResponseCollector {
    private let type: UInt8
    private let decode: @Sendable ([UInt8]) -> Output

    init(type: UInt8, decode: @escaping @Sendable ([UInt8]) -> Output) {
        self.type = type
        self.decode = decode
    }

    public mutating func consume(_ message: QCMessage) -> CollectorStep<Output> {
        guard case .bulk(let frame) = message, frame.type == type else { return .ignored }
        return .finished(decode(frame.body))
    }
}

extension BulkCollector where Output == [QCOxygenDay] {
    public static var oxygen: Self { BulkCollector(type: 0x2A, decode: QCOxygenDay.decode) }
}

extension BulkCollector where Output == [QCNight] {
    public static var sleep: Self { BulkCollector(type: 0x27, decode: QCNight.decode) }
}

extension BulkCollector where Output == Bool {
    /// Confirmação da abertura de sessão; o conteúdo da resposta não é documentado.
    public static func acknowledgement(type: UInt8) -> Self {
        BulkCollector(type: type) { _ in true }
    }
}
