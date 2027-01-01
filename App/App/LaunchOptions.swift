import BandCore
import BandDemo
import Foundation

/// Opções de inicialização usadas pelos testes de interface. Não existem na versão instalada.
struct LaunchOptions {
    /// Preferências descartáveis e banco real só na memória.
    var isTesting = false
    var skipsWelcome = false
    /// A abertura animada atrasaria cada teste; só o que a examina a liga de volta.
    var showsOpening = true
    var scenario: DemoScenario?
    var tab: AppTab?
    var now: Date?
    var appearance: AppSettings.Appearance?

    static var current: LaunchOptions {
        #if DEBUG
            LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        #else
            LaunchOptions()
        #endif
    }

    init() {}

    init(arguments: [String]) {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
                return nil
            }
            return arguments[index + 1]
        }
        isTesting = arguments.contains("--teste")
        skipsWelcome = arguments.contains("--sem-boas-vindas")
        showsOpening = !isTesting || arguments.contains("--abertura")
        scenario = value(after: "--demonstracao").flatMap(DemoScenario.init(rawValue:))
        tab = value(after: "--aba").flatMap(AppTab.init(rawValue:))
        appearance = value(after: "--aparencia").flatMap(AppSettings.Appearance.init(rawValue:))
        now = value(after: "--agora").flatMap { try? Date($0, strategy: .iso8601) }
    }
}
