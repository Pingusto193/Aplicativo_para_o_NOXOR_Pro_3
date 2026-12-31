import BandBluetooth
import BandCore
import BandDemo
import BandPersistence
import BandProtocol
import Foundation
import Testing

@testable import BandSync

@MainActor
@Suite("Controlador da pulseira", .timeLimit(.minutes(1)))
struct BandControllerTests {
    /// Defeitos da próxima ligação: a pulseira pode "melhorar" entre uma conexão e outra.
    @MainActor
    final class NextFaults {
        var value: SimulatedBandFaults
        init(_ value: SimulatedBandFaults) { self.value = value }
    }

    /// Pedidos para o sistema não suspender o app: quantos foram feitos e quantos seguem abertos.
    @MainActor
    final class Awake {
        var requests = 0
        var held = 0
    }

    @MainActor
    final class Bench {
        let id = UUID()
        let nextFaults: NextFaults
        let central: SimulatedCentral
        let store: HealthStore
        let preferences: InMemoryBandPreferences
        let controller: BandController
        let awake = Awake()

        init(
            faults: SimulatedBandFaults = .init(), remembered: Bool = false, clockAllowed: Bool? = nil,
            radio: RadioState = .poweredOn, connectedToPhone: Bool = false, kind: HealthStore.Kind = .real,
            name: String? = "Pulseira"
        ) throws {
            let id = id
            let content = demoContent()
            let nextFaults = NextFaults(faults)
            self.nextFaults = nextFaults
            central = SimulatedCentral(
                entries: [
                    .init(
                        peripheral: DiscoveredPeripheral(
                            id: id, name: name, rssi: connectedToPhone ? nil : -50,
                            isConnectedToPhone: connectedToPhone, lastSeen: fixedNow),
                        makeLink: { SimulatedBand(id: id, content: content, faults: nextFaults.value) })
                ], initialState: radio)
            store = try HealthStore(inMemory: kind)
            preferences = InMemoryBandPreferences(
                rememberedBand: remembered ? RememberedBand(id: id, name: name) : nil,
                allowsClockAdjustment: clockAllowed)
            let awake = awake
            controller = BandController(
                central: central, store: store, preferences: preferences, clock: fixedClock, timing: .testing,
                keepAwake: {
                    awake.requests += 1
                    awake.held += 1
                    return { awake.held -= 1 }
                })
        }

        var band: SimulatedBand? { central.links[id] }

        func wait(
            _ description: String, sourceLocation: SourceLocation = #_sourceLocation,
            until condition: () -> Bool
        ) async {
            for _ in 0..<1_000 {
                if condition() { return }
                try? await Task.sleep(for: .milliseconds(5))
            }
            Issue.record("Não aconteceu: \(description) (estado: \(controller.state))", sourceLocation: sourceLocation)
        }

        var isSynced: Bool {
            if case .syncCompleted = controller.state { return true }
            return false
        }

        var hasFailed: Bool {
            if case .communicationError = controller.state { return true }
            return false
        }
    }

    @Test("O Bluetooth só é ligado quando a pessoa decide: criar o controlador não pede permissão")
    func lazyActivation() async throws {
        let bench = try Bench()
        defer { bench.controller.shutdown() }
        #expect(!bench.controller.isActive)
        #expect(bench.central.radioState == .unknown)
        #expect(bench.controller.state == .disconnected(.neverPaired))
    }

    @Test("Buscar, conectar, identificar e sincronizar")
    func fullPath() async throws {
        let bench = try Bench()
        defer { bench.controller.shutdown() }
        let controller = bench.controller
        // Um toque basta, mesmo que o rádio ainda não esteja pronto.
        controller.startScan()
        await bench.wait("pulseira na lista") { controller.discovered.count == 1 }
        #expect(controller.state == .scanning)

        controller.connect(to: controller.discovered[0])
        await bench.wait("sincronização concluída") { bench.isSynced }
        #expect(controller.identity?.firmwareRevision == "SIMULADA_1.00.00")
        #expect(controller.identity?.protocolID == QCGATT.protocolID)
        #expect(controller.battery?.level == 76)
        #expect(controller.compatibility?.verdict == .compatible)
        #expect(bench.preferences.rememberedBand?.id == bench.id)
        #expect(try await bench.store.statistics().nightCount == 7)
        #expect(controller.lastRun?.trigger == .automatic)
        #expect(controller.dataRevision == 1)
    }

    @Test("O app pede para não ser suspenso só enquanto lê a pulseira, e sempre libera")
    func staysAwakeWhileReading() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronizando") {
            if case .syncing = bench.controller.state { true } else { false }
        }
        #expect(bench.awake.held > 0)
        await bench.wait("tudo liberado") { bench.isSynced && bench.awake.held == 0 }

        let before = bench.awake.requests
        await bench.controller.refresh()
        #expect(bench.awake.requests == before + 1)
        #expect(bench.awake.held == 0)

        // Falha no meio da leitura também libera.
        let failed = try await failedBench()
        defer { failed.controller.shutdown() }
        await failed.wait("tudo liberado") { failed.awake.held == 0 }
        #expect(failed.awake.requests > 0)
    }

    @Test("Sem autorização, o relógio da pulseira nunca é tocado")
    func clockNeedsConsent() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        let clockWrites = { bench.band?.receivedWrites.filter { $0[0] == 0x01 }.count }
        #expect(clockWrites() == 0)
        #expect(bench.controller.capabilities == nil)

        bench.controller.setClockAdjustmentAllowed(true)
        await bench.wait("recursos lidos") { bench.controller.capabilities != nil }
        #expect(clockWrites() == 1)
        #expect(bench.controller.capabilities?.heartRateVariability == true)
        #expect(bench.preferences.allowsClockAdjustment == true)
    }

    @Test("Pulseira conhecida reconecta sozinha e volta a sincronizar depois de uma queda")
    func reconnection() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("primeira sincronização") { bench.isSynced }

        bench.central.isInRange = false
        bench.central.simulateLinkLoss(of: bench.id)
        await bench.wait("espera pela pulseira") {
            bench.controller.state == .disconnected(.waitingForBand)
        }
        #expect(bench.central.connectionCount == 1)

        bench.central.isInRange = true
        await bench.wait("nova conexão") { bench.central.connectionCount == 2 && bench.isSynced }
    }

    @Test("Desconexão manual não reconecta sozinha; o pedido de reconexão funciona")
    func manualDisconnect() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        bench.controller.disconnect()
        #expect(bench.controller.state == .disconnected(.byUser))
        try await Task.sleep(for: .milliseconds(60))
        #expect(bench.central.connectionCount == 1)
        #expect(bench.controller.state == .disconnected(.byUser))

        bench.controller.reconnect()
        await bench.wait("reconexão") { bench.central.connectionCount == 2 && bench.isSynced }
    }

    @Test("Bluetooth desligado e religado: volta sozinho")
    func radioCycle() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        bench.central.setRadio(.poweredOff)
        await bench.wait("rádio desligado") {
            bench.controller.state == .bluetoothUnavailable(.poweredOff)
        }
        #expect(bench.controller.session == nil)
        bench.central.setRadio(.poweredOn)
        await bench.wait("reconexão") { bench.central.connectionCount == 2 && bench.isSynced }
    }

    @Test("Permissão negada aparece como tal")
    func permissionDenied() async throws {
        let bench = try Bench(radio: .unauthorized)
        defer { bench.controller.shutdown() }
        bench.controller.startScan()
        await bench.wait("permissão negada") { bench.controller.state == .permissionDenied }
        #expect(bench.controller.discovered.isEmpty)
    }

    @Test("Dispositivo sem o protocolo é recusado, mesmo com o nome certo, e não é memorizado")
    func incompatible() async throws {
        var faults = SimulatedBandFaults()
        faults.structure = .unrelated
        let bench = try Bench(faults: faults, name: "NOXOR PRO 3")
        defer { bench.controller.shutdown() }
        bench.controller.startScan()
        await bench.wait("dispositivo na lista") { bench.controller.discovered.count == 1 }
        bench.controller.connect(to: bench.controller.discovered[0])
        await bench.wait("recusa") {
            if case .incompatible = bench.controller.state { true } else { false }
        }
        #expect(bench.preferences.rememberedBand == nil)
        #expect(bench.controller.compatibility?.verdict == .incompatible)
        // A conexão continua de pé para o diagnóstico mostrar os serviços encontrados.
        #expect(bench.controller.snapshot?.services.count == 2)
        #expect(try await bench.store.latestBand() == nil)
    }

    @Test("Pulseira já conhecida que não responde vira erro de comunicação, não incompatibilidade")
    func knownBandTimeout() async throws {
        var faults = SimulatedBandFaults()
        faults.silentCommands = [0x03]
        let bench = try Bench(faults: faults, remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("erro de comunicação") { bench.hasFailed }
        #expect(bench.preferences.rememberedBand != nil)
    }

    /// Conecta a uma pulseira conhecida que, desta vez, não responde à bateria.
    private func failedBench() async throws -> Bench {
        var faults = SimulatedBandFaults()
        faults.silentCommands = [0x03]
        let bench = try Bench(faults: faults, remembered: true)
        bench.controller.activate()
        await bench.wait("erro de comunicação") { bench.hasFailed }
        bench.nextFaults.value = SimulatedBandFaults()
        return bench
    }

    @Test("Tentar de novo depois de um erro refaz a conexão do zero")
    func retryAfterFailure() async throws {
        let bench = try await failedBench()
        defer { bench.controller.shutdown() }
        let failedLink = try #require(bench.band)
        await bench.controller.retry()
        await bench.wait("sincronização concluída") { bench.isSynced }
        #expect(bench.central.connectionCount == 2)
        #expect(bench.band !== failedLink)
        await #expect(throws: TransportError.disconnected) { try await failedLink.discoverGATT() }
    }

    @Test("Com a pulseira já identificada, tentar de novo repete só a sincronização")
    func retryKeepsWorkingConnection() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        await bench.controller.retry()
        #expect(bench.isSynced)
        #expect(bench.controller.lastRun?.trigger == .manual)
        #expect(bench.central.connectionCount == 1)
    }

    @Test("Buscar depois de um erro solta a conexão antiga e aceita a mesma pulseira")
    func searchAfterFailure() async throws {
        let bench = try await failedBench()
        defer { bench.controller.shutdown() }
        bench.controller.startScan()
        #expect(bench.controller.state == .scanning)
        #expect(bench.controller.session == nil)
        await bench.wait("pulseira na lista") { bench.controller.discovered.count == 1 }
        bench.controller.connect(to: bench.controller.discovered[0])
        await bench.wait("sincronização concluída") { bench.isSynced }
        #expect(bench.central.connectionCount == 2)
    }

    @Test("Voltar ao app refaz sozinho a conexão que tinha falhado")
    func resumeAfterFailure() async throws {
        let bench = try await failedBench()
        defer { bench.controller.shutdown() }
        await bench.controller.resume(syncingAfter: 900)
        await bench.wait("sincronização concluída") { bench.isSynced }
        #expect(bench.central.connectionCount == 2)

        // Com tudo em dia, voltar ao app não sincroniza à toa.
        let run = bench.controller.lastRun
        await bench.controller.resume(syncingAfter: 900)
        #expect(bench.controller.lastRun == run)
    }

    @Test("Primeira conexão que estoura o prazo pode ser repetida no mesmo aparelho")
    func retryFirstConnection() async throws {
        let bench = try Bench()
        defer { bench.controller.shutdown() }
        bench.controller.startScan()
        await bench.wait("pulseira na lista") { bench.controller.discovered.count == 1 }
        bench.central.isInRange = false
        bench.controller.connect(to: bench.controller.discovered[0])
        await bench.wait("erro de comunicação") { bench.hasFailed }
        #expect(bench.preferences.rememberedBand == nil)

        bench.central.isInRange = true
        await bench.controller.retry()
        await bench.wait("sincronização concluída") { bench.isSynced }
        #expect(bench.preferences.rememberedBand?.id == bench.id)
    }

    @Test("Experimentar um aparelho estranho não faz o app esquecer a pulseira de verdade")
    func strangerKeepsRememberedBand() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        let stranger = UUID()
        bench.central.entries.append(
            .init(
                peripheral: DiscoveredPeripheral(id: stranger, name: "Outro", rssi: -70, lastSeen: fixedNow),
                makeLink: {
                    var faults = SimulatedBandFaults()
                    faults.structure = .unrelated
                    return SimulatedBand(id: stranger, content: demoContent(), faults: faults)
                }))
        bench.controller.connect(to: bench.central.entries[1].peripheral)
        await bench.wait("recusa") {
            if case .incompatible = bench.controller.state { true } else { false }
        }
        #expect(bench.preferences.rememberedBand?.id == bench.id)
        #expect(bench.preferences.rememberedBand?.reconnectsAutomatically == true)

        bench.controller.reconnect()
        await bench.wait("volta à pulseira") { bench.isSynced }
        #expect(bench.controller.identity?.peripheralID == bench.id)
    }

    @Test("Sem o canal detalhado, a pulseira é aceita como parcialmente compatível")
    func partialCompatibility() async throws {
        var faults = SimulatedBandFaults()
        faults.refusesBulkNotifications = true
        let bench = try Bench(faults: faults, remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        #expect(bench.controller.compatibility?.verdict == .partiallyCompatible)
        #expect(try await bench.store.statistics().nightCount == 0)
        #expect(try await bench.store.samples(.heartRate, in: lastWeek).isEmpty == false)
    }

    @Test("Pulseira presa ao QWatch Pro no mesmo iPhone aparece na busca")
    func connectedElsewhere() async throws {
        let bench = try Bench(connectedToPhone: true)
        defer { bench.controller.shutdown() }
        bench.controller.startScan()
        await bench.wait("pulseira na lista") { !bench.controller.discovered.isEmpty }
        #expect(bench.controller.discovered.map(\.isConnectedToPhone) == [true])
        #expect(bench.controller.discovered.map(\.hint) == [.possible])
        bench.controller.stopScan()
        #expect(bench.controller.state == .disconnected(.neverPaired))
    }

    @Test("Frequência cardíaca ao vivo mostra valores e grava uma medição")
    func liveHeartRate() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        bench.controller.startLiveHeartRate(limit: .seconds(5))
        await bench.wait("valor ao vivo") { (bench.controller.live?.trail.count ?? 0) >= 5 }
        #expect(bench.controller.live?.phase == .measuring)
        bench.controller.stopLiveHeartRate()
        await bench.wait("medição gravada") { bench.controller.dataRevision == 2 }
        #expect(bench.controller.live?.phase == .finished)
        let day = DayRange(first: today, last: today)
        let live = try await bench.store.samples(.heartRate, in: day).filter { $0.origin == .deviceLive }
        #expect(live.count == 1)
    }

    @Test("Esquecer a pulseira mantém o histórico")
    func forget() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        bench.controller.forgetBand()
        #expect(bench.controller.state == .disconnected(.neverPaired))
        #expect(bench.preferences.rememberedBand == nil)
        #expect(try await bench.store.statistics().nightCount == 7)
    }

    @Test("Última situação aparece sem Bluetooth, lida do banco")
    func offlineStatus() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }

        let offline = BandController(
            central: SimulatedCentral(entries: []), store: bench.store, preferences: bench.preferences,
            clock: fixedClock)
        await offline.loadLastKnownStatus()
        #expect(!offline.isActive)
        #expect(offline.battery?.level == 76)
        #expect(offline.lastSync == fixedNow)
        #expect(offline.identity?.firmwareRevision == "SIMULADA_1.00.00")
        #expect(offline.state == .disconnected(.waitingForBand))
    }

    @Test("Com banco demonstrativo, tudo o que o controlador grava é demonstrativo")
    func demoController() async throws {
        let bench = try Bench(remembered: true, kind: .demo)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        bench.controller.startLiveHeartRate(limit: .milliseconds(200))
        await bench.wait("medição gravada") { bench.controller.dataRevision == 2 }
        let samples = try await bench.store.samples(.heartRate, in: lastWeek)
        #expect(!samples.isEmpty)
        #expect(samples.allSatisfy { $0.origin == .demo })
    }

    @Test("Teste guiado roda sobre a conexão atual e atualiza a compatibilidade")
    func diagnostics() async throws {
        let bench = try Bench(remembered: true)
        defer { bench.controller.shutdown() }
        bench.controller.activate()
        await bench.wait("sincronização concluída") { bench.isSynced }
        var options = DiagnosticRunner.Options()
        options.liveDuration = .milliseconds(100)
        let context = DiagnosticReport.Context(
            appName: "App", appVersion: "0", systemVersion: "iOS", isSimulated: true)
        let report = await bench.controller.runDiagnostics(options: options, context: context) { _ in }
        #expect(report?.compatibility.verdict == .compatible)
        #expect(bench.controller.compatibility == report?.compatibility)
    }
}
