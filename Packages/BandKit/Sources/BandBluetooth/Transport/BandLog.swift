import BandProtocol
import Foundation

/// Registro técnico da comunicação, mantido somente na memória.
///
/// Os bytes trocados com a pulseira contêm medições de saúde. Por isso o registro nunca é
/// gravado em disco nem enviado: só sai do app se a pessoa tocar em compartilhar.
public final class BandLog: @unchecked Sendable {
    public struct Entry: Identifiable, Hashable, Sendable {
        public enum Kind: String, Sendable {
            case info, sent, received, warning, failure
        }
        public let id: Int
        public let date: Date
        public let kind: Kind
        public let text: String
        public let bytes: [UInt8]?
        /// Posição do primeiro byte que pode ser uma medição de saúde; `nil` quando não há.
        public let healthDataStart: Int?
    }

    private let lock = NSLock()
    private let capacity: Int
    private var buffer: [Entry] = []
    private var nextID = 0

    public init(capacity: Int = 4_000) {
        self.capacity = capacity
    }

    public func record(
        _ kind: Entry.Kind, _ text: String, bytes: [UInt8]? = nil, healthDataStart: Int? = nil,
        date: Date = Date()
    ) {
        lock.withLock {
            buffer.append(
                Entry(
                    id: nextID, date: date, kind: kind, text: text, bytes: bytes,
                    healthDataStart: healthDataStart.map { min($0, bytes?.count ?? 0) }))
            nextID += 1
            if buffer.count > capacity { buffer.removeFirst(buffer.count - capacity) }
        }
    }

    /// Muda a cada novo registro; a tela usa para saber se precisa redesenhar.
    public var revision: Int { lock.withLock { nextID } }

    public var entries: [Entry] { lock.withLock { buffer } }

    public func entries(after id: Int) -> [Entry] {
        lock.withLock { Array(buffer.drop { $0.id <= id }) }
    }

    public func clear() { lock.withLock { buffer.removeAll() } }

    /// Texto para compartilhar. Sem `includingHealthData`, cada quadro com medições mostra só a
    /// parte estrutural e quantos bytes foram omitidos.
    public func text(includingHealthData: Bool, from firstID: Int = 0) -> String {
        entries.lazy.filter { $0.id >= firstID }.map { entry in
            var line = "\(Self.time(entry.date)) \(Self.symbol(entry.kind)) \(entry.text)"
            if let bytes = entry.bytes {
                if let start = entry.healthDataStart, !includingHealthData {
                    line += " [\(HexText.string(bytes.prefix(start))) … \(bytes.count - start) bytes omitidos]"
                } else {
                    line += " [\(HexText.string(bytes))]"
                }
            }
            return line
        }.joined(separator: "\n")
    }

    private static func symbol(_ kind: Entry.Kind) -> String {
        switch kind {
        case .info: "•"
        case .sent: "→"
        case .received: "←"
        case .warning: "!"
        case .failure: "✕"
        }
    }

    static func time(_ date: Date) -> String {
        let milliseconds = Int((date.timeIntervalSince1970 * 1_000).rounded(.down))
        let offset = TimeZone.current.secondsFromGMT(for: date)
        let ofDay = ((milliseconds / 1_000 + offset) % 86_400 + 86_400) % 86_400
        func pad(_ value: Int, _ width: Int = 2) -> String {
            let text = String(value)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(pad(ofDay / 3_600)):\(pad(ofDay / 60 % 60)):\(pad(ofDay % 60)).\(pad(milliseconds % 1_000, 3))"
    }
}
