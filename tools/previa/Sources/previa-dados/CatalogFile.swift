import BandBluetooth
import BandCore
import BandDashboard
import BandDemo

/// O que não muda de um cenário para outro: nome do app, cenários, fichas das medições e o exame da pulseira
/// simulada.
struct CatalogFile: Encodable {
    struct Scenario: Encodable {
        let id: String
        let title: String
        let summary: String
        let symbol: String
    }

    struct Fact: Encodable {
        let label: String
        let text: String
    }

    struct Check: Encodable {
        let title: String
        let evidence: String
        let passed: Bool
    }

    let name: String
    let version: String
    let scenarios: [Scenario]
    let descriptors: [String: [Fact]]
    let verdict: String
    let checks: [Check]
    /// Ordem em que a sincronização lê cada assunto.
    let categories: [String]
    let periods: [String: PeriodJSON]

    init(name: String, version: String, examination: CompatibilityReport?) {
        self.name = name
        self.version = version
        scenarios = DemoScenario.allCases.map {
            Scenario(id: $0.rawValue, title: $0.title, summary: $0.summary, symbol: $0.symbolName)
        }
        descriptors = Dictionary(
            uniqueKeysWithValues: ["heart_rate", "hrv", "spo2", "stress"].compactMap { id in
                MetricCatalog.descriptor(id).map { (id, Self.facts($0)) }
            })
        verdict = examination?.verdict.label ?? ""
        checks = (examination?.checks ?? []).map {
            Check(title: $0.title, evidence: $0.evidence, passed: $0.result == .passed)
        }
        categories = DataCategory.allCases.map(\.label)
        periods = Dictionary(
            uniqueKeysWithValues: HistoryPeriod.allCases.map { ($0.rawValue, PeriodJSON($0)) })
    }

    private static func facts(_ descriptor: MetricDescriptor) -> [Fact] {
        [
            Fact(label: "Origem", text: descriptor.origin.label),
            Fact(label: "Unidade", text: descriptor.unit),
            Fact(label: "Coleta", text: descriptor.collectionInterval),
            Fact(label: "Disponibilidade", text: descriptor.availability),
            Fact(label: "Leitura dos dados", text: descriptor.decoding),
            Fact(label: "Limitações", text: descriptor.limitations),
            Fact(label: "Situação", text: descriptor.stage.label),
        ]
    }
}

/// O nome do período e as formas dele no meio de uma frase.
struct PeriodJSON: Encodable {
    let title: String
    let previous: String
    let inPrevious: String
    let toPrevious: String

    init(_ period: HistoryPeriod) {
        title = period.title
        previous = period.previousTitle
        inPrevious = period.inPreviousTitle
        toPrevious = period.toPreviousTitle
    }
}
