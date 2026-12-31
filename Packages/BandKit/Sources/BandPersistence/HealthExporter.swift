import BandCore
import Foundation

/// Exportação completa, em arquivos abertos, feita inteiramente no aparelho.
public struct HealthExporter: Sendable {
    public enum Format: String, CaseIterable, Sendable, Identifiable {
        /// Tabela única, com `;` e vírgula decimal: abre direto no Excel em português.
        case csv
        /// Estrutura completa, para programas e para uma futura importação.
        case json

        public var id: String { rawValue }
    }

    public static let jsonFormatName = "band-health-export"
    public static let jsonVersion = 1

    private let store: HealthStore

    public init(store: HealthStore) { self.store = store }

    /// Escreve o arquivo em `directory` e devolve o endereço. Lê o banco mês a mês, para não
    /// carregar anos de histórico na memória. Quem chama deve apagar o arquivo depois de usar.
    public func export(
        _ format: Format, in range: DayRange, to directory: URL, now: Date = Date(),
        timeZone: TimeZone = .current
    ) async throws -> URL {
        let prefix = store.kind == .demo ? "DEMONSTRACAO-" : ""
        let today = LocalDay(now, in: timeZone).isoString
        let url = directory.appendingPathComponent("\(prefix)dados-de-saude-\(today).\(format.rawValue)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
            attributes[.protectionKey] = FileProtectionType.complete
        #endif
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: attributes) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        do {
            switch format {
            case .csv: try await writeCSV(range, to: file)
            case .json: try await writeJSON(range, to: file, now: now, timeZone: timeZone)
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        return url
    }

    static func chunks(of range: DayRange, size: Int = 31) -> [DayRange] {
        stride(from: 0, to: range.count, by: size).map { offset in
            let first = range.first.adding(days: offset)
            return DayRange(first: first, last: min(range.last, first.adding(days: size - 1)))
        }
    }

    // MARK: CSV

    static let csvHeader =
        "tipo;dia;inicio;duracao_segundos;valor;minimo;maximo;unidade;procedencia;qualidade"

    private func writeCSV(_ range: DayRange, to file: FileHandle) async throws {
        // O marcador inicial faz o Excel reconhecer os acentos.
        try file.write(contentsOf: Data("\u{FEFF}\(Self.csvHeader)\r\n".utf8))
        for chunk in Self.chunks(of: range) {
            try Task.checkCancellation()
            var lines = ""
            for metric in MetricKind.allCases {
                for sample in try await store.samples(metric, in: chunk) {
                    lines += Self.line(
                        metric.exportName, sample.day, sample.start, sample.utcOffset, sample.duration,
                        sample.value, sample.minimum, sample.maximum, metric.exportUnit, sample.origin,
                        sample.quality == .plausible ? "plausivel" : "fora_da_faixa")
                }
            }
            for interval in try await store.activity(in: chunk) {
                for (name, value, unit) in [
                    ("passos", Double(interval.steps), "passos"),
                    ("distancia", interval.distanceMeters, "m"),
                    ("calorias_ativas", interval.activeEnergy, "kcal"),
                ] {
                    lines += Self.line(
                        name, interval.day, interval.start, interval.utcOffset, interval.duration, value,
                        nil, nil, unit, interval.origin, "")
                }
            }
            for session in try await store.sleep(in: chunk, includingNaps: true) {
                for segment in session.segments {
                    lines += Self.line(
                        "sono_\(segment.stage.exportName)", session.day, segment.start, session.utcOffset,
                        TimeInterval(segment.minutes * 60), Double(segment.minutes), nil, nil, "min",
                        session.origin, "")
                }
            }
            try file.write(contentsOf: Data(lines.utf8))
        }
    }

    private static func line(
        _ kind: String, _ day: LocalDay, _ start: Date, _ offset: Int, _ duration: TimeInterval,
        _ value: Double, _ minimum: Double?, _ maximum: Double?, _ unit: String, _ origin: DataOrigin,
        _ quality: String
    ) -> String {
        [
            kind, day.isoString, timestamp(start, offset: offset), String(Int(duration)), decimal(value),
            minimum.map(decimal) ?? "", maximum.map(decimal) ?? "", unit, origin.rawValue, quality,
        ].joined(separator: ";") + "\r\n"
    }

    static func decimal(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded(), abs(rounded) < 1e15 { return String(Int(rounded)) }
        return String(rounded).replacingOccurrences(of: ".", with: ",")
    }

    /// ISO 8601 com o deslocamento do momento da medição: `2026-12-31T07:30:00-03:00`.
    static func timestamp(_ date: Date, offset: Int) -> String {
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + offset
        let day = LocalDay(Date(timeIntervalSince1970: TimeInterval(local)), in: TimeZone(secondsFromGMT: 0)!)
        let second = local - day.daysSinceEpoch * 86_400
        func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        let sign = offset < 0 ? "-" : "+"
        let minutes = abs(offset) / 60
        return
            "\(day.isoString)T\(pad(second / 3_600)):\(pad(second / 60 % 60)):\(pad(second % 60))\(sign)\(pad(minutes / 60)):\(pad(minutes % 60))"
    }

    // MARK: JSON

    private struct Header: Encodable {
        let format = HealthExporter.jsonFormatName
        let version = HealthExporter.jsonVersion
        let isDemo: Bool
        let exportedAt: String
        let firstDay: LocalDay
        let lastDay: LocalDay
        /// Sem o identificador Bluetooth, que serviria para rastrear o aparelho.
        let band: Band?

        struct Band: Encodable {
            let name: String?
            let hardware: String?
            let firmware: String?
            let protocolID: String?
        }
    }

    private struct SampleRecord: Encodable {
        let metric: String
        let day: LocalDay
        let start: String
        let durationSeconds: Int
        let value: Double
        let minimum: Double?
        let maximum: Double?
        let unit: String
        let origin: DataOrigin
        let isPlausible: Bool
    }

    private struct ActivityRecord: Encodable {
        let day: LocalDay
        let start: String
        let durationSeconds: Int
        let steps: Int
        let distanceMeters: Double
        let activeEnergyKilocalories: Double
        let origin: DataOrigin
    }

    private struct SleepRecord: Encodable {
        struct Segment: Encodable {
            let stage: SleepStage
            let start: String
            let minutes: Int
        }
        let day: LocalDay
        let start: String
        let end: String
        let isNap: Bool
        let origin: DataOrigin
        let segments: [Segment]
    }

    private func writeJSON(
        _ range: DayRange, to file: FileHandle, now: Date, timeZone: TimeZone
    ) async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        func text(_ value: some Encodable) throws -> String {
            String(decoding: try encoder.encode(value), as: UTF8.self)
        }

        let band = try await store.latestBand()
        let header = Header(
            isDemo: store.kind == .demo,
            exportedAt: Self.timestamp(now, offset: timeZone.secondsFromGMT(for: now)),
            firstDay: range.first, lastDay: range.last,
            band: band.map {
                .init(
                    name: $0.advertisedName, hardware: $0.hardwareRevision, firmware: $0.firmwareRevision,
                    protocolID: $0.protocolID)
            })
        try file.write(contentsOf: Data("{\"header\":\(try text(header))".utf8))

        let chunks = Self.chunks(of: range)
        try await writeArray("samples", chunks, to: file) { chunk in
            var records: [String] = []
            for metric in MetricKind.allCases {
                for sample in try await store.samples(metric, in: chunk) {
                    records.append(
                        try text(
                            SampleRecord(
                                metric: metric.rawValue, day: sample.day,
                                start: Self.timestamp(sample.start, offset: sample.utcOffset),
                                durationSeconds: Int(sample.duration), value: sample.value,
                                minimum: sample.minimum, maximum: sample.maximum, unit: metric.exportUnit,
                                origin: sample.origin, isPlausible: sample.quality == .plausible)))
                }
            }
            return records
        }
        try await writeArray("activity", chunks, to: file) { chunk in
            try await store.activity(in: chunk).map { interval in
                try text(
                    ActivityRecord(
                        day: interval.day, start: Self.timestamp(interval.start, offset: interval.utcOffset),
                        durationSeconds: Int(interval.duration), steps: interval.steps,
                        distanceMeters: interval.distanceMeters,
                        activeEnergyKilocalories: interval.activeEnergy, origin: interval.origin))
            }
        }
        try await writeArray("sleep", chunks, to: file) { chunk in
            try await store.sleep(in: chunk, includingNaps: true).map { session in
                try text(
                    SleepRecord(
                        day: session.day, start: Self.timestamp(session.start, offset: session.utcOffset),
                        end: Self.timestamp(session.end, offset: session.utcOffset), isNap: session.isNap,
                        origin: session.origin,
                        segments: session.segments.map {
                            .init(
                                stage: $0.stage,
                                start: Self.timestamp($0.start, offset: session.utcOffset),
                                minutes: $0.minutes)
                        }))
            }
        }
        try file.write(contentsOf: Data("}\n".utf8))
    }

    private func writeArray(
        _ name: String, _ chunks: [DayRange], to file: FileHandle,
        records: (DayRange) async throws -> [String]
    ) async throws {
        try file.write(contentsOf: Data(",\"\(name)\":[".utf8))
        var isFirst = true
        for chunk in chunks {
            try Task.checkCancellation()
            let items = try await records(chunk)
            guard !items.isEmpty else { continue }
            try file.write(contentsOf: Data(((isFirst ? "" : ",") + items.joined(separator: ",")).utf8))
            isFirst = false
        }
        try file.write(contentsOf: Data("]".utf8))
    }
}

extension MetricKind {
    var exportName: String {
        switch self {
        case .heartRate: "frequencia_cardiaca"
        case .heartRateVariability: "hrv"
        case .oxygenSaturation: "spo2"
        case .stress: "estresse"
        }
    }

    var exportUnit: String {
        switch self {
        case .heartRate: "bpm"
        case .heartRateVariability: "ms"
        case .oxygenSaturation: "%"
        case .stress: "0-100"
        }
    }
}

extension SleepStage {
    var exportName: String {
        switch self {
        case .awake: "acordado"
        case .rem: "rem"
        case .light: "leve"
        case .deep: "profundo"
        }
    }
}
