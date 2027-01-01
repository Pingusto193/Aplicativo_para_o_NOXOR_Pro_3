import BandBluetooth
import BandCore
import BandDashboard
import BandDemo
import BandPersistence
import BandSync
import Foundation

/// Gera, para cada cenário de demonstração, os números que as telas mostram, com o mesmo código do app: a
/// pulseira simulada alimenta o banco e o `DashboardBuilder` faz as contas. Só dados fictícios.
///
/// Uso: previa-dados <pasta-de-saída> <nome-do-app> <versão>
@main
struct PreviewData {
    /// Instante fixo, para os arquivos não mudarem a cada geração.
    static let now = ISO8601DateFormatter().date(from: "2026-12-30T21:10:00-03:00")!
    static let timeZone = TimeZone(identifier: "America/Sao_Paulo")!

    @MainActor
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 4 else {
            print("Uso: previa-dados <pasta-de-saída> <nome-do-app> <versão>")
            exit(1)
        }
        let output = URL(fileURLWithPath: arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        var examination: CompatibilityReport?
        for scenario in DemoScenario.allCases {
            let provider = try MockDataProvider(
                scenario: scenario, clock: .fixed(now, timeZone), replyDelay: .milliseconds(1))
            try await provider.prepare()
            try await settle(provider)
            if provider.controller.compatibility?.verdict == .compatible {
                examination = provider.controller.compatibility
            }
            try write(try await ScenarioFile(provider), to: output, named: scenario.rawValue)
        }
        try write(
            CatalogFile(name: arguments[2], version: arguments[3], examination: examination), to: output,
            named: "catalogo")
    }

    /// Espera a pulseira simulada terminar de sincronizar, para a bateria e os dados serem os finais.
    @MainActor
    private static func settle(_ provider: MockDataProvider) async throws {
        guard provider.controller.rememberedBand != nil, provider.scenario != .bandDisconnected else { return }
        for _ in 0..<600 {
            if case .syncCompleted = provider.status.state { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        print("aviso: \(provider.scenario.rawValue) não terminou de sincronizar")
    }

    private static func write(_ content: some Encodable, to folder: URL, named name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let bytes = try encoder.encode(content)
        try bytes.write(to: folder.appendingPathComponent("\(name).json"))
        print("\(name): \(bytes.count) bytes")
    }
}
