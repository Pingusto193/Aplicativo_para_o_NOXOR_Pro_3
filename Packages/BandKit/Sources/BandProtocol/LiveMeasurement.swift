import Foundation

/// Um quadro de medição ao vivo (0x69).
public struct QCLiveReading: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case measuring
        /// A pulseira diz que não está bem encaixada no pulso.
        case notWorn
        case failed(code: UInt8)
    }

    public let kind: QCLiveKind
    public let status: Status
    /// Valor pronto, quando a pulseira já calculou.
    public let value: Int?
    /// Intervalo entre dois batimentos, em milissegundos (só na frequência cardíaca).
    public let beatInterval: Int?

    public init?(_ frame: QCFrame) {
        // Só 0x69 carrega medição ao vivo. Aceitar outro comando faria um pacote de histórico
        // parecer um batimento.
        guard frame.command == 0x69, !frame.isError, let kind = QCLiveKind(rawValue: frame[1])
        else { return nil }
        self.kind = kind
        switch frame[2] {
        case 0: status = .measuring
        case 1: status = .notWorn
        default: status = .failed(code: frame[2])
        }
        let raw = Int(frame[3])
        switch kind {
        case .heartRate:
            value = status == .measuring && (30...220).contains(raw) ? raw : nil
            let interval = Int(frame.bytes.u16le(at: 6))
            beatInterval = status == .measuring && (300...2_000).contains(interval) ? interval : nil
        case .oxygenSaturation:
            value = status == .measuring && (50...100).contains(raw) ? raw : nil
            beatInterval = nil
        case .stress:
            value = status == .measuring && (1...100).contains(raw) ? raw : nil
            beatInterval = nil
        }
    }
}

/// Estabiliza a frequência cardíaca ao vivo.
///
/// Alguns firmwares mandam o valor zerado e apenas o intervalo entre batimentos. Um intervalo
/// isolado oscila muito, então o app usa a mediana dos últimos e só mostra um número depois de
/// `minimumBeats`. Nada é inventado: sem intervalos válidos, não há valor.
public struct LiveHeartRateEstimator: Sendable {
    private let window: Int
    private let minimumBeats: Int
    private var intervals: [Int] = []
    private var lastRawInterval: Int?

    public init(window: Int = 8, minimumBeats: Int = 3) {
        self.window = window
        self.minimumBeats = minimumBeats
    }

    public mutating func observe(_ reading: QCLiveReading) -> Int? {
        guard reading.kind == .heartRate else { return nil }
        if let value = reading.value {
            intervals.removeAll()
            return value
        }
        guard let interval = reading.beatInterval else { return nil }
        // A pulseira repete o último intervalo até detectar outro batimento.
        guard interval != lastRawInterval else { return current }
        lastRawInterval = interval
        intervals.append(interval)
        if intervals.count > window { intervals.removeFirst() }
        return current
    }

    private var current: Int? {
        guard intervals.count >= minimumBeats else { return nil }
        let sorted = intervals.sorted()
        let middle = sorted.count / 2
        let median =
            sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2 : Double(sorted[middle])
        return Int((60_000 / median).rounded())
    }
}

/// Avisos que a pulseira envia por conta própria.
public enum QCNotice: Hashable, Sendable {
    case newHeartRateData
    case newOxygenData
    case newActivityData
    case battery(level: Int, isCharging: Bool)
    case liveActivity(steps: Int, kilocalories: Double, distanceMeters: Int)
    case other(type: UInt8)

    public init?(_ frame: QCFrame) {
        guard frame.command == 0x73, !frame.isError else { return nil }
        switch frame[1] {
        case 0x01: self = .newHeartRateData
        case 0x03: self = .newOxygenData
        case 0x04: self = .newActivityData
        case 0x0C where frame[2] <= 100:
            self = .battery(level: Int(frame[2]), isCharging: frame[3] != 0)
        case 0x12:
            self = .liveActivity(
                steps: frame.bytes.u24be(at: 2),
                kilocalories: Double(frame.bytes.u24be(at: 5)) / 1_000,
                distanceMeters: frame.bytes.u24be(at: 8))
        default: self = .other(type: frame[1])
        }
    }
}
