import BandCore
import BandDashboard
import BandDemo
import Foundation
import Testing

@testable import BandApp

@MainActor
@Suite("Inicialização e troca de fontes")
struct AppModelTests {
    private func makeModel(_ arguments: String...) -> AppModel {
        AppModel(options: LaunchOptions(arguments: ["--teste"] + arguments))
    }

    private func source(_ model: AppModel) -> DataSource? {
        if case .ready(let source) = model.phase { source } else { nil }
    }

    @Test("A primeira abertura mostra as boas-vindas")
    func firstLaunch() {
        let model = makeModel()
        model.start()
        guard case .welcome = model.phase else {
            Issue.record("Esperava as boas-vindas")
            return
        }
        model.finishWelcome()
        #expect(source(model)?.isDemo == false)
    }

    @Test("Demonstração e dados reais usam bancos diferentes")
    func demoIsSeparate() async throws {
        let model = makeModel("--sem-boas-vindas")
        model.start()
        let real = try #require(source(model))
        #expect(!real.isDemo)

        await model.startDemo(.typicalDay)
        let demo = try #require(source(model))
        #expect(demo.isDemo)
        #expect(demo.provider.store !== real.provider.store)
        #expect(try await demo.provider.store.statistics().sampleCount > 0)

        model.leaveDemo()
        let after = try #require(source(model))
        #expect(!after.isDemo)
        #expect(after.provider.store === real.provider.store)
        #expect(try await after.provider.store.statistics().sampleCount == 0)
        #expect(model.settings.demoScenario == nil)
    }

    @Test("Apagar dados só atinge a fonte real")
    func deletionTargetsRealStore() async throws {
        let model = makeModel("--sem-boas-vindas")
        model.start()
        await model.startDemo(.typicalDay)
        let demo = try #require(source(model))
        try await model.deleteAllHealthData()
        #expect(try await demo.provider.store.statistics().sampleCount > 0)
    }
}

@MainActor
@Suite("Opções de inicialização")
struct LaunchOptionsTests {
    @Test("Lê todas as opções")
    func parsing() {
        let options = LaunchOptions(arguments: [
            "app", "--teste", "--sem-boas-vindas", "--demonstracao", "poorSleep", "--aba", "saude", "--agora",
            "2026-12-30T18:40:00-03:00", "--aparencia", "light",
        ])
        #expect(options.isTesting)
        #expect(options.skipsWelcome)
        #expect(options.scenario == .poorSleep)
        #expect(options.tab == .health)
        #expect(options.appearance == .light)
        #expect(options.now?.timeIntervalSince1970 == 1_798_666_800)
    }

    @Test("Valores desconhecidos são ignorados")
    func unknownValues() {
        let options = LaunchOptions(arguments: ["app", "--demonstracao", "inexistente", "--aba"])
        #expect(options.scenario == nil)
        #expect(options.tab == nil)
        #expect(!options.isTesting)
    }
}

@MainActor
@Suite("Preferências")
struct AppSettingsTests {
    @Test("São guardadas e lidas de volta")
    func persistence() throws {
        let suite = "testes-preferencias-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = AppSettings(defaults: defaults)
        #expect(first.appearance == .dark)
        #expect(!first.includesBackup)
        #expect(!first.hasSeenWelcome)
        #expect(first.demoScenario == nil)

        first.profileName = "Ana"
        first.goals = Goals(steps: 10_500, sleepMinutes: 450)
        first.appearance = .system
        first.distanceUnit = .miles
        first.includesBackup = true
        first.demoScenario = .longHistory

        let second = AppSettings(defaults: defaults)
        #expect(second.profileName == "Ana")
        #expect(second.goals == Goals(steps: 10_500, sleepMinutes: 450))
        #expect(second.appearance == .system)
        #expect(second.distanceUnit == .miles)
        #expect(second.includesBackup)
        #expect(second.demoScenario == .longHistory)

        second.demoScenario = nil
        #expect(AppSettings(defaults: defaults).demoScenario == nil)
    }
}
