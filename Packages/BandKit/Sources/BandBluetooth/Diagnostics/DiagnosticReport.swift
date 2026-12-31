import BandCore
import BandProtocol
import Foundation

/// Uma etapa do teste guiado, com o que foi realmente observado.
public struct DiagnosticStep: Identifiable, Hashable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case structure, identity, battery, schedules, heartRate, activity, stress, heartRateVariability,
            oxygenSaturation, sleep, clock, live

        public var title: String {
            switch self {
            case .structure: "Serviços Bluetooth"
            case .identity: "Identificação e firmware"
            case .battery: "Bateria"
            case .schedules: "Medição automática"
            case .heartRate: "Frequência cardíaca"
            case .activity: "Passos, distância e calorias"
            case .stress: "Estresse"
            case .heartRateVariability: "HRV"
            case .oxygenSaturation: "SpO₂"
            case .sleep: "Sono"
            case .clock: "Relógio e recursos"
            case .live: "FC ao vivo"
            }
        }
    }

    public enum Status: String, Hashable, Sendable {
        case pending, running
        /// Respondeu em formato conhecido, com dados.
        case passed
        /// Respondeu em formato conhecido, mas sem nada guardado.
        case noData
        /// A pulseira disse que não conhece o comando, ou falta o canal.
        case unsupported
        case failed
        case skipped

        public var label: String {
            switch self {
            case .pending: "Aguardando"
            case .running: "Testando"
            case .passed: "Funcionou"
            case .noData: "Respondeu sem dados"
            case .unsupported: "Não suportado"
            case .failed: "Falhou"
            case .skipped: "Não executado"
            }
        }
    }

    /// Um valor para conferir com o QWatch Pro. É dado de saúde.
    public struct Reading: Hashable, Sendable {
        public let label: String
        public let value: String

        public init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    public var id: Kind { kind }
    public let kind: Kind
    public var status: Status = .pending
    /// Observações técnicas, sem medições de saúde.
    public var notes: [String] = []
    public var readings: [Reading] = []
    /// A pulseira só respondeu depois que o app abriu a sessão detalhada.
    public internal(set) var neededDetailedSession = false

    public init(_ kind: Kind) { self.kind = kind }
}

/// Resultado completo do teste guiado.
public struct DiagnosticReport: Sendable {
    public struct Context: Sendable {
        public var appName: String
        public var appVersion: String
        public var systemVersion: String
        /// Verdadeiro quando o teste rodou contra a pulseira simulada.
        public var isSimulated: Bool

        public init(appName: String, appVersion: String, systemVersion: String, isSimulated: Bool) {
            self.appName = appName
            self.appVersion = appVersion
            self.systemVersion = systemVersion
            self.isSimulated = isSimulated
        }
    }

    public let context: Context
    public let startedAt: Date
    public let finishedAt: Date
    public let identity: BandIdentity
    public let snapshot: GATTSnapshot
    public let compatibility: CompatibilityReport
    public let steps: [DiagnosticStep]
    let firstLogEntry: Int

    /// Sono e SpO₂ só chegam se a sessão detalhada for aberta também nas sincronizações.
    public var needsDetailedSession: Bool { steps.contains(where: \.neededDetailedSession) }

    /// Texto para compartilhar.
    ///
    /// - Parameter includingHealthData: quando falso, valores medidos e bytes que podem contê-los
    ///   são omitidos. O identificador da pulseira nunca é incluído.
    public func text(includingHealthData: Bool, log: BandLog) -> String {
        var lines: [String] = []
        lines.append("RELATÓRIO DE COMPATIBILIDADE")
        lines.append("\(context.appName) \(context.appVersion) · \(context.systemVersion)")
        lines.append(Self.date(startedAt))
        if context.isSimulated {
            lines.append("ATENÇÃO: PULSEIRA SIMULADA. Este relatório não é evidência de compatibilidade.")
        }
        lines.append(
            includingHealthData
                ? "Conteúdo: completo, COM medições de saúde." : "Conteúdo: resumo técnico, sem medições de saúde.")
        lines.append("")

        lines.append("VEREDITO: \(compatibility.verdict.label)")
        for check in compatibility.checks {
            lines.append("  [\(Self.symbol(check.result))] \(check.title): \(check.evidence)")
        }
        lines.append("")

        lines.append("DISPOSITIVO")
        for (label, value) in [
            ("Nome anunciado", identity.advertisedName), ("Fabricante", identity.manufacturer),
            ("Hardware", identity.hardwareRevision), ("Firmware", identity.firmwareRevision),
            ("Software", identity.softwareRevision),
        ] {
            lines.append("  \(label): \(value ?? "não informado")")
        }
        lines.append("")

        lines.append("SERVIÇOS E CARACTERÍSTICAS")
        for service in snapshot.services {
            lines.append("  \(service.uuid)" + (service.uuid.knownName.map { "  — \($0)" } ?? ""))
            for characteristic in service.characteristics {
                lines.append(
                    "    \(characteristic.uuid)  [\(characteristic.properties.labels.joined(separator: ", "))]"
                        + (characteristic.uuid.knownName.map { "  — \($0)" } ?? ""))
            }
        }
        lines.append("")

        lines.append("ETAPAS")
        for step in steps {
            lines.append("  \(step.kind.title): \(step.status.label)")
            for note in step.notes { lines.append("    - \(note)") }
            if includingHealthData {
                for reading in step.readings { lines.append("    • \(reading.label): \(reading.value)") }
            } else if !step.readings.isEmpty {
                lines.append("    • \(step.readings.count) valor(es) omitido(s)")
            }
        }
        lines.append("")

        lines.append("REGISTRO TÉCNICO")
        lines.append(log.text(includingSensitiveBytes: includingHealthData, from: firstLogEntry))
        return lines.joined(separator: "\n") + "\n"
    }

    private static func symbol(_ result: CompatibilityCheck.Result) -> String {
        switch result {
        case .passed: "ok"
        case .failed: "falhou"
        case .notTested: "?"
        }
    }

    private static func date(_ date: Date) -> String {
        let zone = TimeZone.current
        let day = LocalDay(date, in: zone)
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + zone.secondsFromGMT(for: date)
        return "\(day.isoString) \(DiagnosticRunner.clockText((local - day.daysSinceEpoch * 86_400) / 60))"
    }
}
