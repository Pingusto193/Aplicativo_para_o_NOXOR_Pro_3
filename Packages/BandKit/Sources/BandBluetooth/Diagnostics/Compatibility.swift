import BandCore
import BandProtocol
import Foundation

/// Uma verificação com resultado observado, nunca presumido.
public struct CompatibilityCheck: Hashable, Sendable, Identifiable, Codable {
    public enum Result: String, Hashable, Sendable, Codable {
        case passed, failed, notTested
    }

    public enum Subject: String, Hashable, Sendable, Codable, CaseIterable {
        case commandChannel
        case bulkChannel
        case battery
        case history
        case detailedHistory
    }

    public var id: Subject { subject }
    public let subject: Subject
    public let title: String
    public var result: Result
    public var evidence: String

    public init(subject: Subject, title: String, result: Result, evidence: String) {
        self.subject = subject
        self.title = title
        self.result = result
        self.evidence = evidence
    }
}

/// Veredito construído a partir de serviços, características e respostas válidas.
/// O nome Bluetooth não entra na conta.
public struct CompatibilityReport: Hashable, Sendable, Codable {
    public enum Verdict: String, Hashable, Sendable, Codable {
        /// Canais corretos, bateria e pelo menos um histórico lidos com sucesso.
        case compatible
        /// O canal de comandos funciona, mas sono e SpO₂ não estão acessíveis.
        case partiallyCompatible
        /// Falta o canal de comandos ou a pulseira não responde como a família conhecida.
        case incompatible
        /// Ainda não há evidência suficiente.
        case inconclusive

        public var label: String {
            switch self {
            case .compatible: "Compatível"
            case .partiallyCompatible: "Parcialmente compatível"
            case .incompatible: "Incompatível"
            case .inconclusive: "Inconclusivo"
            }
        }
    }

    public private(set) var checks: [CompatibilityCheck]

    public init(checks: [CompatibilityCheck]) { self.checks = checks }

    public mutating func update(
        _ subject: CompatibilityCheck.Subject, _ result: CompatibilityCheck.Result, evidence: String
    ) {
        guard let index = checks.firstIndex(where: { $0.subject == subject }) else { return }
        // Um sucesso já observado não é apagado por uma falha passageira posterior.
        if checks[index].result == .passed, result != .passed { return }
        checks[index].result = result
        checks[index].evidence = evidence
    }

    public func result(_ subject: CompatibilityCheck.Subject) -> CompatibilityCheck.Result {
        checks.first { $0.subject == subject }?.result ?? .notTested
    }

    public var verdict: Verdict {
        if result(.commandChannel) == .failed || result(.battery) == .failed { return .incompatible }
        guard result(.commandChannel) == .passed, result(.battery) == .passed else { return .inconclusive }
        guard result(.history) == .passed else { return .inconclusive }
        if result(.bulkChannel) == .failed || result(.detailedHistory) == .failed {
            return .partiallyCompatible
        }
        return result(.detailedHistory) == .passed ? .compatible : .inconclusive
    }
}

public enum CompatibilityEvaluator {
    /// Primeira parte do exame: apenas a estrutura GATT, antes de enviar qualquer comando.
    public static func evaluate(_ snapshot: GATTSnapshot) -> CompatibilityReport {
        CompatibilityReport(checks: [
            channelCheck(
                .commandChannel, "Canal de comandos", in: snapshot,
                write: BandSession.commandWrite, notify: BandSession.commandNotify),
            channelCheck(
                .bulkChannel, "Canal detalhado (sono e SpO₂)", in: snapshot,
                write: BandSession.bulkWrite, notify: BandSession.bulkNotify),
            CompatibilityCheck(
                subject: .battery, title: "Resposta válida de bateria", result: .notTested,
                evidence: "Ainda não consultada"),
            CompatibilityCheck(
                subject: .history, title: "Histórico em formato conhecido", result: .notTested,
                evidence: "Ainda não consultado"),
            CompatibilityCheck(
                subject: .detailedHistory, title: "Sono ou SpO₂ em formato conhecido", result: .notTested,
                evidence: "Ainda não consultado"),
        ])
    }

    private static func channelCheck(
        _ subject: CompatibilityCheck.Subject, _ title: String, in snapshot: GATTSnapshot,
        write: GATTAddress, notify: GATTAddress
    ) -> CompatibilityCheck {
        guard snapshot.contains(service: write.service) else {
            return CompatibilityCheck(
                subject: subject, title: title, result: .failed, evidence: "Serviço ausente")
        }
        let writable = snapshot.properties(of: write).map {
            $0.contains(.write) || $0.contains(.writeWithoutResponse)
        }
        let notifiable = snapshot.properties(of: notify).map {
            $0.contains(.notify) || $0.contains(.indicate)
        }
        switch (writable, notifiable) {
        case (true?, true?):
            return CompatibilityCheck(
                subject: subject, title: title, result: .passed,
                evidence: "Serviço e características presentes")
        case (nil, _), (_, nil):
            return CompatibilityCheck(
                subject: subject, title: title, result: .failed, evidence: "Faltam características")
        default:
            return CompatibilityCheck(
                subject: subject, title: title, result: .failed,
                evidence: "Características sem as permissões necessárias")
        }
    }
}
