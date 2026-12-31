import BandCore
import Foundation

/// Resultado de oferecer uma mensagem a um coletor.
public enum CollectorStep<Output: Sendable>: Sendable {
    /// A mensagem não faz parte desta resposta.
    case ignored
    /// Aceita; ainda faltam partes.
    case pending
    /// Resposta completa.
    case finished(Output)
    /// A pulseira respondeu com o bit de erro: comando não suportado.
    case unsupported
}

/// Junta as várias partes de uma resposta. Cada comando tem o seu coletor, e nenhum deles
/// conhece Bluetooth, relógio de parede ou banco de dados.
public protocol ResponseCollector<Output>: Sendable {
    associatedtype Output: Sendable
    mutating func consume(_ message: QCMessage) -> CollectorStep<Output>
    /// O que pode ser aproveitado se a espera terminar antes da última parte.
    func partialOutput() -> Output?
}

extension ResponseCollector {
    public func partialOutput() -> Output? { nil }

    /// Conveniência para testes e diagnóstico: processa uma sequência inteira.
    public static func collect(_ messages: [QCMessage], with collector: Self) -> Output? {
        var collector = collector
        for message in messages {
            if case .finished(let output) = collector.consume(message) { return output }
        }
        return collector.partialOutput()
    }
}

// MARK: - Respostas de um único quadro

/// Coletor para respostas que cabem em um quadro de 16 bytes.
public struct SingleFrameCollector<Output: Sendable>: ResponseCollector {
    private let command: UInt8
    private let decode: @Sendable (QCFrame) -> Output?

    public init(command: UInt8, decode: @escaping @Sendable (QCFrame) -> Output?) {
        self.command = command
        self.decode = decode
    }

    public mutating func consume(_ message: QCMessage) -> CollectorStep<Output> {
        guard case .command(let frame) = message, frame.command == command else { return .ignored }
        if frame.isError { return .unsupported }
        guard let output = decode(frame) else { return .ignored }
        return .finished(output)
    }
}

public struct QCBattery: Hashable, Sendable {
    public let level: Int
    public let isCharging: Bool

    public init?(_ frame: QCFrame) {
        guard frame.command == 0x03, frame[1] <= 100 else { return nil }
        level = Int(frame[1])
        isCharging = frame[2] != 0
    }

    public static var collector: SingleFrameCollector<QCBattery> {
        SingleFrameCollector(command: 0x03) { QCBattery($0) }
    }
}

/// Recursos que a pulseira declara ao receber o acerto de relógio.
public struct QCCapabilities: Hashable, Sendable {
    public let raw: [UInt8]

    public init?(_ frame: QCFrame) {
        guard frame.command == 0x01 else { return nil }
        raw = Array(frame.bytes[1..<15])
    }

    public var temperature: Bool { raw[0] == 1 }
    public var oxygenSaturation: Bool { raw[3] & 0x02 != 0 }
    public var bloodPressure: Bool { raw[3] & 0x04 != 0 }
    public var detailedSleep: Bool { raw[8] == 1 }
    public var stress: Bool { raw[13] & 0x10 != 0 }
    public var heartRateVariability: Bool { raw[13] & 0x20 != 0 }

    public static var collector: SingleFrameCollector<QCCapabilities> {
        SingleFrameCollector(command: 0x01) { QCCapabilities($0) }
    }
}

/// Medição automática: ligada ou não, e a cada quantos minutos (quando informado).
public struct QCSchedule: Hashable, Sendable {
    public let isEnabled: Bool
    public let intervalMinutes: Int?

    public init(isEnabled: Bool, intervalMinutes: Int?) {
        self.isEnabled = isEnabled
        self.intervalMinutes = intervalMinutes
    }

    public static func collector(command: UInt8) -> SingleFrameCollector<QCSchedule> {
        SingleFrameCollector(command: command) { frame in
            // [comando][1 = leitura][1 ligado / outro desligado][intervalo, só na FC]
            guard frame[1] == 0x01 else { return nil }
            let interval = command == 0x16 && frame[3] > 0 ? Int(frame[3]) : nil
            return QCSchedule(isEnabled: frame[2] == 1, intervalMinutes: interval)
        }
    }
}

/// Totais do dia, em big-endian de 24 bits.
public struct QCTodaySummary: Hashable, Sendable {
    public let steps: Int
    public let runningSteps: Int
    public let kilocalories: Double
    public let distanceMeters: Int

    public init?(_ frame: QCFrame) {
        guard frame.command == 0x48 else { return nil }
        steps = frame.bytes.u24be(at: 1)
        runningSteps = frame.bytes.u24be(at: 4)
        kilocalories = Double(frame.bytes.u24be(at: 7)) / 1_000
        distanceMeters = frame.bytes.u24be(at: 10)
    }

    public static var collector: SingleFrameCollector<QCTodaySummary> {
        SingleFrameCollector(command: 0x48) { QCTodaySummary($0) }
    }
}

/// Junta quadros crus de um comando até a espera acabar. Usado apenas no diagnóstico,
/// para comandos de leitura cujo formato de resposta ainda não é conhecido.
public struct RawFramesCollector: ResponseCollector {
    private let command: UInt8
    private let limit: Int
    private var frames: [QCFrame] = []

    public init(command: UInt8, limit: Int = 32) {
        self.command = command
        self.limit = limit
    }

    public mutating func consume(_ message: QCMessage) -> CollectorStep<[QCFrame]> {
        guard case .command(let frame) = message, frame.command == command else { return .ignored }
        if frame.isError { return .unsupported }
        frames.append(frame)
        return frames.count >= limit ? .finished(frames) : .pending
    }

    public func partialOutput() -> [QCFrame]? { frames.isEmpty ? nil : frames }
}

// MARK: - Linhas do tempo do dia

public struct QCTimelinePoint: Hashable, Sendable {
    /// Minutos desde a meia-noite, no relógio da pulseira.
    public let minute: Int
    public let value: Int

    public init(minute: Int, value: Int) {
        self.minute = minute
        self.value = value
    }
}

/// Valores de um dia em uma grade regular. Só contém posições realmente medidas.
public struct QCTimeline: Hashable, Sendable {
    /// Dia informado pela própria pulseira, quando ela informa.
    public var reportedDay: LocalDay?
    public var intervalMinutes: Int
    public var points: [QCTimelinePoint]
    /// Falso quando faltaram pacotes.
    public var isComplete: Bool
    /// Formato deduzido da resposta (só estresse e HRV).
    public var layout: SlotHistoryCollector.Layout?

    public init(
        reportedDay: LocalDay? = nil, intervalMinutes: Int, points: [QCTimelinePoint],
        isComplete: Bool, layout: SlotHistoryCollector.Layout? = nil
    ) {
        self.reportedDay = reportedDay
        self.intervalMinutes = intervalMinutes
        self.points = points
        self.isComplete = isComplete
        self.layout = layout
    }

    static func empty(interval: Int) -> QCTimeline {
        QCTimeline(intervalMinutes: interval, points: [], isComplete: true)
    }
}

/// Histórico de frequência cardíaca (0x15).
///
/// - pacote 0: `[quantidade de pacotes, contando este][intervalo em minutos]`
/// - pacote 1: meia-noite do dia (u32, hora local escrita como UTC) e 9 valores
/// - pacotes seguintes: 13 valores
///
/// Os valores são posicionados pelo índice do pacote, não pela ordem de chegada; assim, um
/// pacote perdido deixa uma lacuna em vez de deslocar o resto do dia.
public struct HeartRateHistoryCollector: ResponseCollector {
    private static let valuesInFirstPacket = 9
    private static let valuesPerPacket = 13

    private var packetCount: Int?
    private var interval = 5
    private var anchor: UInt32?
    private var received: Set<Int> = []
    private var values: [Int: Int] = [:]

    public init() {}

    public mutating func consume(_ message: QCMessage) -> CollectorStep<QCTimeline> {
        guard case .command(let frame) = message, frame.command == 0x15 else { return .ignored }
        if frame.isError { return .unsupported }

        let index = Int(frame.index)
        switch index {
        case 0xFF:
            return .finished(output(isComplete: true) ?? .empty(interval: interval))
        case 0:
            packetCount = Int(frame[2])
            if (1...60).contains(frame[3]) { interval = Int(frame[3]) }
            if packetCount == 0 { return .finished(.empty(interval: interval)) }
        case 1:
            anchor = frame.bytes.u32le(at: 2)
            store(frame.bytes[6..<15], from: 0)
            received.insert(1)
        default:
            store(
                frame.bytes[2..<15],
                from: Self.valuesInFirstPacket + (index - 2) * Self.valuesPerPacket)
            received.insert(index)
        }

        if let packetCount, received.count >= packetCount - 1, let output = output(isComplete: true) {
            return .finished(output)
        }
        return .pending
    }

    public func partialOutput() -> QCTimeline? {
        received.isEmpty ? nil : output(isComplete: false)
    }

    private mutating func store(_ slice: ArraySlice<UInt8>, from slot: Int) {
        for (offset, value) in slice.enumerated() where value != 0 {
            values[slot + offset] = Int(value)
        }
    }

    private func output(isComplete: Bool) -> QCTimeline? {
        guard let anchor else { return nil }
        let anchorMinute = Int(anchor % 86_400) / 60
        let points = values.keys.sorted().compactMap { slot -> QCTimelinePoint? in
            let minute = anchorMinute + slot * interval
            guard minute < 1_440 else { return nil }
            return QCTimelinePoint(minute: minute, value: values[slot]!)
        }
        return QCTimeline(
            reportedDay: LocalDay(daysSinceEpoch: Int(anchor / 86_400)),
            intervalMinutes: interval, points: points, isComplete: isComplete)
    }
}

/// Histórico em posições de 30 minutos: estresse (0x37) e HRV (0x39).
///
/// As referências públicas divergem sobre o segundo byte do primeiro pacote: para o Gadgetbridge
/// ele não é uma medição; para o OpenH59 é o valor de 0h. Pedindo um dia anterior, a pulseira
/// devolve ali o número do dia pedido, o que permite descobrir o formato a partir da resposta.
/// Quando se pede "hoje", um zero naquela posição é ambíguo: vale o formato já aprendido em outro
/// dia (`knownLayout`) ou, na falta dele, o do Gadgetbridge, que alinha as capturas reais às horas
/// cheias (ver docs/BLE_PROTOCOL.md).
public struct SlotHistoryCollector: ResponseCollector {
    public enum Layout: String, Codable, Sendable {
        /// O byte repete o dia pedido; o primeiro pacote tem 12 valores.
        case dayEcho
        /// Não há eco; todos os pacotes têm 13 valores.
        case plain
    }

    private let command: UInt8
    private let requestedDaysAgo: Int
    private let knownLayout: Layout?
    private var packetCount: Int?
    private var interval = 30
    private var packets: [Int: [UInt8]] = [:]

    public static func stress(daysAgo: Int, knownLayout: Layout? = nil) -> SlotHistoryCollector {
        SlotHistoryCollector(command: 0x37, requestedDaysAgo: daysAgo, knownLayout: knownLayout)
    }

    public static func hrv(daysAgo: Int, knownLayout: Layout? = nil) -> SlotHistoryCollector {
        SlotHistoryCollector(command: 0x39, requestedDaysAgo: daysAgo, knownLayout: knownLayout)
    }

    private init(command: UInt8, requestedDaysAgo: Int, knownLayout: Layout?) {
        self.command = command
        self.requestedDaysAgo = requestedDaysAgo
        self.knownLayout = knownLayout
    }

    public mutating func consume(_ message: QCMessage) -> CollectorStep<QCTimeline> {
        guard case .command(let frame) = message, frame.command == command else { return .ignored }
        if frame.isError { return .unsupported }

        let index = Int(frame.index)
        switch index {
        case 0xFF:
            return .finished(packets.isEmpty ? .empty(interval: interval) : output(isComplete: true))
        case 0:
            packetCount = Int(frame[2])
            if (1...240).contains(frame[3]) { interval = Int(frame[3]) }
            if packetCount == 0 { return .finished(.empty(interval: interval)) }
        default:
            packets[index] = Array(frame.bytes[2..<15])
        }
        if let packetCount, packets.count >= packetCount - 1 {
            return .finished(output(isComplete: true))
        }
        return .pending
    }

    public func partialOutput() -> QCTimeline? {
        packets.isEmpty ? nil : output(isComplete: false)
    }

    /// Formato deduzido da resposta. `nil` enquanto o primeiro pacote não chega.
    public var inferredLayout: Layout? {
        guard let first = packets[1]?.first else { return nil }
        guard Int(first) == requestedDaysAgo else { return .plain }
        return requestedDaysAgo == 0 ? knownLayout ?? .dayEcho : .dayEcho
    }

    private func output(isComplete: Bool) -> QCTimeline {
        let layout = inferredLayout ?? .dayEcho
        var points: [QCTimelinePoint] = []
        for index in packets.keys.sorted() {
            let isFirst = index == 1
            let skip = layout == .dayEcho && isFirst ? 1 : 0
            let firstSlot: Int
            switch layout {
            case .dayEcho: firstSlot = isFirst ? 0 : 12 + (index - 2) * 13
            case .plain: firstSlot = (index - 1) * 13
            }
            for (offset, value) in packets[index]!.dropFirst(skip).enumerated() where value != 0 {
                let minute = (firstSlot + offset) * interval
                if minute < 1_440 { points.append(QCTimelinePoint(minute: minute, value: Int(value))) }
            }
        }
        return QCTimeline(
            intervalMinutes: interval, points: points, isComplete: isComplete, layout: inferredLayout)
    }
}

// MARK: - Atividade

public struct QCActivityRecord: Hashable, Sendable {
    public let day: LocalDay
    /// Posição de 15 minutos dentro do dia (0…95).
    public let quarter: Int
    public let steps: Int
    public let kilocalories: Double
    public let distanceMeters: Int

    public init(day: LocalDay, quarter: Int, steps: Int, kilocalories: Double, distanceMeters: Int) {
        self.day = day
        self.quarter = quarter
        self.steps = steps
        self.kilocalories = kilocalories
        self.distanceMeters = distanceMeters
    }
}

public struct QCActivityHistory: Hashable, Sendable {
    public var records: [QCActivityRecord]
    public var isComplete: Bool

    public init(records: [QCActivityRecord], isComplete: Bool) {
        self.records = records
        self.isComplete = isComplete
    }

    /// A pulseira não informa a duração de cada registro. Se todos começam em hora cheia,
    /// ela está somando por hora; caso contrário, por 15 minutos.
    public var inferredRecordMinutes: Int {
        records.count >= 2 && records.allSatisfy { $0.quarter % 4 == 0 } ? 60 : 15
    }
}

/// Passos, distância e calorias (0x43).
///
/// - cabeçalho: `[0xF0][quantidade][1 = calorias em centésimos de kcal]`
/// - registro: data em BCD, posição de 15 min, índice, total, e três valores u16
public struct ActivityHistoryCollector: ResponseCollector {
    private var usesCentikilocalories = false
    private var records: [Int: QCActivityRecord] = [:]
    private var received: Set<Int> = []
    private var expected: Int?

    public init() {}

    public mutating func consume(_ message: QCMessage) -> CollectorStep<QCActivityHistory> {
        guard case .command(let frame) = message, frame.command == 0x43 else { return .ignored }
        if frame.isError { return .unsupported }

        switch frame.index {
        case 0xFF:
            return .finished(output(isComplete: true))
        case 0xF0:
            expected = Int(frame[2])
            usesCentikilocalories = frame[3] == 1
            if expected == 0 { return .finished(output(isComplete: true)) }
            return .pending
        default:
            let packet = Int(frame[5])
            let total = Int(frame[6])
            received.insert(packet)
            if let record = record(from: frame) { records[packet] = record }
            let goal = total > 0 ? total : expected ?? Int.max
            return received.count >= goal ? .finished(output(isComplete: true)) : .pending
        }
    }

    public func partialOutput() -> QCActivityHistory? {
        records.isEmpty ? nil : output(isComplete: false)
    }

    private func record(from frame: QCFrame) -> QCActivityRecord? {
        guard let year = frame[1].decimalFromBCD, let month = frame[2].decimalFromBCD,
            let dayOfMonth = frame[3].decimalFromBCD, frame[4] < 96,
            let day = LocalDay(year: 2_000 + year, month: month, day: dayOfMonth)
        else { return nil }
        let rawEnergy = Double(frame.bytes.u16le(at: 7))
        return QCActivityRecord(
            day: day, quarter: Int(frame[4]), steps: Int(frame.bytes.u16le(at: 9)),
            kilocalories: usesCentikilocalories ? rawEnergy / 100 : rawEnergy / 1_000,
            distanceMeters: Int(frame.bytes.u16le(at: 11)))
    }

    private func output(isComplete: Bool) -> QCActivityHistory {
        QCActivityHistory(
            records: records.keys.sorted().map { records[$0]! }, isComplete: isComplete)
    }
}
