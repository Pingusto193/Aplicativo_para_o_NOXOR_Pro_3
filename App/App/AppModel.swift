import BandBluetooth
import BandCore
import BandDemo
import BandPersistence
import BandSync
import Foundation
import Observation

/// Estado global: o que está aberto (boas-vindas, dados reais ou demonstração), o dia e a aba.
@Observable
final class AppModel {
    enum Phase {
        case starting
        case welcome
        case ready(DataSource)
        case failed(String)
    }

    let settings: AppSettings
    let clock: BandClock
    let showsOpening: Bool
    private(set) var phase: Phase = .starting
    /// Dia civil mostrado pelo app. Muda à meia-noite e quando o fuso do iPhone muda.
    private(set) var today: LocalDay
    private(set) var isPreparingDemo = false
    var tab: AppTab = .today
    /// Janela de conexão. Fica aqui, e não na tela vazia que a abre, porque essa tela some quando
    /// chegam as primeiras medições e levaria a janela junto.
    var isConnecting = false

    @ObservationIgnored private let options: LaunchOptions
    @ObservationIgnored private var real: BluetoothDataProvider?
    @ObservationIgnored private var demo: MockDataProvider?

    /// Intervalo mínimo entre sincronizações automáticas ao abrir o app.
    private static let staleAfter: TimeInterval = 15 * 60

    init(options: LaunchOptions) {
        self.options = options
        showsOpening = options.showsOpening
        if options.isTesting, let defaults = UserDefaults(suiteName: "testes-de-interface") {
            defaults.removePersistentDomain(forName: "testes-de-interface")
            settings = AppSettings(defaults: defaults)
        } else {
            settings = AppSettings()
        }
        clock = options.now.map { BandClock.fixed($0, .current) } ?? BandClock()
        today = clock.today
        if let appearance = options.appearance { settings.appearance = appearance }
        if let scenario = options.scenario { settings.demoScenario = scenario }
        if options.skipsWelcome { settings.hasSeenWelcome = true }
        if let tab = options.tab { self.tab = tab }
    }

    // MARK: Início

    /// Abre o banco e, se já houver uma pulseira escolhida, liga o Bluetooth imediatamente: é o que
    /// permite ao iOS entregar uma conexão restaurada em segundo plano.
    func start() {
        do {
            try openRealSource()
        } catch {
            phase = .failed(
                "Não foi possível abrir o banco de dados deste iPhone. Seus dados não foram apagados.")
            return
        }
        if let scenario = settings.demoScenario {
            Task { await startDemo(scenario) }
        } else {
            showReal()
        }
    }

    private func openRealSource() throws {
        guard real == nil else { return }
        let store: HealthStore
        let preferences: any BandPreferences
        if options.isTesting {
            store = try HealthStore(inMemory: .real)
            preferences = InMemoryBandPreferences()
        } else {
            store = try HealthStore(fileURL: Self.databaseURL)
            preferences = UserDefaultsBandPreferences()
        }
        let controller = BandController(
            central: CoreBluetoothCentral(restoreIdentifier: "\(AppIdentity.bundleIdentifier).central"),
            store: store, preferences: preferences, clock: clock, keepAwake: BackgroundTime.request)
        real = BluetoothDataProvider(controller: controller, store: store, clock: clock)
        if controller.rememberedBand?.reconnectsAutomatically == true { controller.activate() }
        let includesBackup = settings.includesBackup
        Task {
            await controller.loadLastKnownStatus()
            try? await store.setIncludedInBackup(includesBackup)
        }
    }

    private static var databaseURL: URL {
        URL.applicationSupportDirectory.appending(path: "Medicoes/medicoes.sqlite")
    }

    private func showReal() {
        guard let real else { return start() }
        phase = settings.hasSeenWelcome ? .ready(DataSource(real)) : .welcome
    }

    func finishWelcome() {
        settings.hasSeenWelcome = true
        showReal()
    }

    // MARK: Demonstração

    /// Troca as telas para dados fictícios, em um banco à parte. A pulseira real continua
    /// sincronizando com o banco real, sem aparecer aqui.
    func startDemo(_ scenario: DemoScenario) async {
        guard !isPreparingDemo else { return }
        isPreparingDemo = true
        defer { isPreparingDemo = false }
        do {
            let next = try MockDataProvider(scenario: scenario, clock: clock)
            try await next.prepare()
            demo?.controller.shutdown()
            demo = next
            settings.demoScenario = scenario
            phase = .ready(DataSource(next))
        } catch {
            settings.demoScenario = nil
            showReal()
        }
    }

    func leaveDemo() {
        settings.demoScenario = nil
        demo?.controller.shutdown()
        demo = nil
        showReal()
    }

    // MARK: Ciclo de vida

    func becameActive() {
        // Se o iOS abriu o app em segundo plano antes do primeiro desbloqueio, o banco ainda estava
        // cifrado. Agora dá para abrir.
        if case .failed = phase { start() }
        refreshToday()
        guard let controller = real?.controller else { return }
        Task { await controller.resume(syncingAfter: Self.staleAfter) }
    }

    func refreshToday() {
        if today != clock.today { today = clock.today }
    }

    /// Apaga medições e histórico de sincronização da fonte real.
    func deleteAllHealthData() async throws {
        guard let real else { return }
        try await real.store.deleteAllData()
        real.controller.dataWasDeleted()
    }

    func setIncludedInBackup(_ included: Bool) async {
        settings.includesBackup = included
        try? await real?.store.setIncludedInBackup(included)
    }
}
