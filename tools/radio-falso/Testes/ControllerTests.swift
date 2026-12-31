import BandBluetooth
import BandCore
import BandPersistence
import BandProtocol
import CoreBluetooth
import Foundation
import Testing

@testable import BandDemo
@testable import BandSync

private let zone = TimeZone(identifier: "America/Sao_Paulo")!
private let today = LocalDay(year: 2026, month: 12, day: 30)!
private let now = today.date(minutesFromMidnight: 21 * 60 + 30, in: zone)

extension RadioTests {
    /// O app inteiro, menos as telas: controlador, sincronização, banco e o código real do rádio. Do
    /// outro lado do Core Bluetooth falso responde a pulseira simulada.
    @MainActor
    @Suite("Do rádio ao banco", .timeLimit(.minutes(1)))
    struct EndToEnd {
        let band: CBPeripheral
        let store: HealthStore
        let preferences = InMemoryBandPreferences()
        let mood = Mood()

        /// Muda, a pulseira recebe os pedidos e não responde.
        @MainActor
        final class Mood { var isMute = false }

        init() throws {
            store = try HealthStore(inMemory: .real)
            band = Self.makeBand(mood: mood)
            Surroundings.current = Surroundings()
            Surroundings.current.advertising = [band]
        }

        private static func makeBand(mood: Mood) -> CBPeripheral {
            let dataset = DemoGenerator(scenario: .typicalDay, now: now, timeZone: zone).generate()
            let simulated = SimulatedBand(content: SimulatedBandContent(dataset: dataset, today: today))
            let peripheral = CBPeripheral(name: "H59 falsa", table: bandTable)
            peripheral.onWrite = { _, write in
                if mood.isMute { return }
                let service = write.characteristic == QCGATT.commandWrite ? QCGATT.commandService : QCGATT.bulkService
                Task {
                    try await simulated.write(
                        write.bytes, to: GATTAddress(service, write.characteristic), withResponse: false)
                }
            }
            Task { @MainActor [weak peripheral] in
                for await value in simulated.incoming { peripheral?.notify(value.characteristic.text, value.bytes) }
            }
            return peripheral
        }

        private func makeController() -> BandController {
            var timing = BandSession.Timing.testing
            timing.firstReply = .milliseconds(500)
            timing.silence = .milliseconds(200)
            timing.bulkReply = .milliseconds(800)
            return BandController(
                central: CoreBluetoothCentral(restoreIdentifier: "teste"), store: store, preferences: preferences,
                clock: .fixed(now, zone), timing: timing)
        }

        private func wait(
            _ description: String, for controller: BandController,
            sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool
        ) async {
            for _ in 0..<2_000 {
                if condition() { return }
                try? await Task.sleep(for: .milliseconds(5))
            }
            Issue.record("Não aconteceu: \(description) (estado: \(controller.state))", sourceLocation: sourceLocation)
        }

        private func isSynced(_ controller: BandController) -> Bool {
            if case .syncCompleted = controller.state { true } else { false }
        }

        private func manager() throws -> CBCentralManager { try #require(CBCentralManager.latest) }

        @Test("Buscar, conectar, identificar e guardar o histórico")
        func fullPath() async throws {
            let controller = makeController()
            defer { controller.shutdown() }
            controller.startScan()
            await wait("pulseira na lista", for: controller) { controller.discovered.count == 1 }
            controller.connect(to: controller.discovered[0])
            await wait("sincronização", for: controller) { isSynced(controller) }

            #expect(controller.compatibility?.verdict == .compatible)
            #expect(controller.identity?.firmwareRevision == "FALSA_1.0")
            #expect(controller.lastRun?.outcome == .succeeded)
            #expect(try await store.statistics().nightCount == 7)
            #expect(preferences.rememberedBand?.id == band.identifier)
            // Nenhuma escrita com confirmação, e nada além da lista permitida.
            #expect(band.writes.allSatisfy { $0.type == .withoutResponse })
            for write in band.writes {
                let channel: QCChannel = write.characteristic == QCGATT.commandWrite ? .command : .bulk
                try QCWriteGuard.validate(write.bytes, channel: channel)
            }
        }

        @Test("Sair do alcance e voltar: reconecta sozinha, com um único pedido pendente")
        func outOfRange() async throws {
            preferences.rememberedBand = RememberedBand(id: band.identifier, name: band.name)
            let controller = makeController()
            defer { controller.shutdown() }
            controller.activate()
            await wait("primeira sincronização", for: controller) { isSynced(controller) }

            let manager = try manager()
            manager.lose(band)
            await wait("espera", for: controller) { controller.state == .disconnected(.waitingForBand) }
            try await Task.sleep(for: .milliseconds(100))
            #expect(manager.connectRequests == 2)
            manager.bringBack(band)
            await wait("nova sincronização", for: controller) { isSynced(controller) }
            #expect(manager.connectRequests == 2)
        }

        @Test("Desconectar pelo app não reconecta; reconectar a pedido funciona na hora")
        func manualDisconnection() async throws {
            preferences.rememberedBand = RememberedBand(id: band.identifier, name: band.name)
            let controller = makeController()
            defer { controller.shutdown() }
            controller.activate()
            await wait("primeira sincronização", for: controller) { isSynced(controller) }

            controller.disconnect()
            try await Task.sleep(for: .milliseconds(100))
            #expect(controller.state == .disconnected(.byUser))
            #expect(band.state == .disconnected)
            #expect(try manager().connectRequests == 1)

            // Sem esperar o encerramento terminar.
            controller.reconnect()
            controller.disconnect()
            controller.reconnect()
            await wait("nova sincronização", for: controller) { isSynced(controller) }
        }

        @Test("Desligar e ligar o Bluetooth do iPhone")
        func radioToggle() async throws {
            preferences.rememberedBand = RememberedBand(id: band.identifier, name: band.name)
            let controller = makeController()
            defer { controller.shutdown() }
            controller.activate()
            await wait("primeira sincronização", for: controller) { isSynced(controller) }

            try manager().setRadio(.poweredOff)
            await wait("rádio desligado", for: controller) {
                controller.state == .bluetoothUnavailable(.poweredOff)
            }
            #expect(controller.session == nil)
            try manager().setRadio(.poweredOn)
            await wait("nova sincronização", for: controller) { isSynced(controller) }
        }

        @Test("Relançado em segundo plano, o app aproveita a conexão que o iOS guardou")
        func backgroundRelaunch() async throws {
            preferences.rememberedBand = RememberedBand(id: band.identifier, name: band.name)
            band.restoreConnection()
            Surroundings.current.advertising = []
            Surroundings.current.restored = [band]
            let controller = makeController()
            defer { controller.shutdown() }
            controller.activate()
            await wait("sincronização", for: controller) { isSynced(controller) }
            #expect(try manager().connectRequests == 0)
        }

        @Test("Relançado porque a pulseira voltou, o app usa a conexão que acabou de chegar")
        func relaunchedByConnection() async throws {
            preferences.rememberedBand = RememberedBand(id: band.identifier, name: band.name)
            band.restorePendingConnection()
            Surroundings.current.advertising = []
            Surroundings.current.restored = [band]
            let controller = makeController()
            defer { controller.shutdown() }
            controller.activate()
            await wait("sincronização", for: controller) { isSynced(controller) }
            #expect(try manager().connectRequests == 0)
        }

        @Test("Pulseira conectada ao iPhone por outro app aparece na busca e serve")
        func connectedToPhone() async throws {
            Surroundings.current.advertising = []
            Surroundings.current.connectedToPhone = [band]
            let controller = makeController()
            defer { controller.shutdown() }
            controller.startScan()
            await wait("pulseira na lista", for: controller) { controller.discovered.first?.isConnectedToPhone == true }
            controller.connect(to: controller.discovered[0])
            await wait("sincronização", for: controller) { isSynced(controller) }
        }

        @Test("Aparelho errado é recusado; escolher o certo em seguida funciona")
        func wrongDevice() async throws {
            let headset = CBPeripheral(name: "Fone") {
                [CBService("180A", [CBCharacteristic("2A26", .read, value: "9")]), CBService("180D", [CBCharacteristic("2A37", .notify)])]
            }
            Surroundings.current.advertising = [headset, band]
            let controller = makeController()
            defer { controller.shutdown() }
            controller.startScan()
            await wait("dois aparelhos", for: controller) { controller.discovered.count == 2 }
            controller.connect(to: try #require(controller.discovered.first { $0.id == headset.identifier }))
            await wait("recusa", for: controller) {
                if case .incompatible = controller.state { true } else { false }
            }
            #expect(headset.writes.isEmpty)
            #expect(preferences.rememberedBand == nil)

            controller.startScan()
            await wait("a pulseira na nova busca", for: controller) {
                controller.discovered.contains { $0.id == band.identifier }
            }
            controller.connect(to: try #require(controller.discovered.first { $0.id == band.identifier }))
            await wait("sincronização", for: controller) { isSynced(controller) }
            #expect(headset.state == .disconnected)
        }

        /// Cada semente é outra sequência de imprevistos. No fim tudo volta ao normal, e o app precisa
        /// voltar a sincronizar sem ficar preso em nenhum estado.
        @Test("Imprevistos em momentos aleatórios nunca deixam o app preso", arguments: seeds)
        func randomTrouble(seed: UInt64) async throws {
            var random = SeededGenerator(seed: seed)
            preferences.rememberedBand = RememberedBand(id: band.identifier, name: band.name)
            let controller = makeController()
            defer { controller.shutdown() }
            controller.activate()
            let manager = try manager()
            var story: [String] = []

            for _ in 0..<8 {
                try await Task.sleep(for: .milliseconds(Int.random(in: 0...120, using: &random)))
                let events: [(String, () -> Void)] = [
                    ("saiu do alcance", { manager.lose(band) }),
                    ("voltou ao alcance", { manager.bringBack(band) }),
                    ("rádio desligado", { manager.setRadio(.poweredOff) }),
                    ("rádio reiniciando", { manager.setRadio(.resetting) }),
                    ("rádio ligado", { manager.setRadio(.poweredOn) }),
                    ("serviços mudaram", { band.changeServices() }),
                    ("pulseira muda", { mood.isMute = true }),
                    ("pulseira responde", { mood.isMute = false }),
                    ("app aberto", { Task { await controller.resume(syncingAfter: 0) } }),
                    ("sincronizar", { Task { await controller.refresh() } }),
                    ("desconectar", { controller.disconnect() }),
                    ("reconectar", { controller.reconnect() }),
                    ("buscar", { controller.startScan() }),
                    ("escolher", { if let found = controller.discovered.first { controller.connect(to: found) } }),
                ]
                let (name, action) = events.randomElement(using: &random)!
                story.append("\(name) [\(controller.state.title)]")
                action()
            }

            mood.isMute = false
            if manager.state != .poweredOn { manager.setRadio(.poweredOn) }
            manager.bringBack(band)
            if preferences.rememberedBand?.reconnectsAutomatically == false { controller.reconnect() }
            // Os avisos chegam ao controlador um pouco depois.
            try await Task.sleep(for: .milliseconds(50))
            // A pessoa abre o app algumas vezes: basta para tudo voltar.
            for _ in 0..<3 where !isSynced(controller) {
                try await Task.sleep(for: .milliseconds(700))
                await controller.resume(syncingAfter: 0)
            }
            await wait("voltar a sincronizar depois de: \(story.joined(separator: "; "))", for: controller) {
                isSynced(controller)
            }
            await controller.refresh()
            #expect(
                isSynced(controller) && controller.lastRun?.outcome == .succeeded,
                "\(controller.state) depois de: \(story.joined(separator: "; "))")
        }

        /// Poucas em cada execução; para uma busca longa, SEMENTES=1-500.
        nonisolated static let seeds: ClosedRange<UInt64> = {
            let limits = (ProcessInfo.processInfo.environment["SEMENTES"] ?? "1-12").split(separator: "-").compactMap { UInt64($0) }
            return limits[0]...limits[1]
        }()

        @Test("Pulseira longe na primeira conexão: avisa em vez de esperar para sempre, e tentar de novo funciona")
        func tooFar() async throws {
            let controller = makeController()
            defer { controller.shutdown() }
            controller.startScan()
            await wait("pulseira na lista", for: controller) { controller.discovered.count == 1 }
            band.isNear = false
            controller.connect(to: controller.discovered[0])
            await wait("erro", for: controller) {
                if case .communicationError = controller.state { true } else { false }
            }
            band.isNear = true
            await controller.retry()
            await wait("sincronização", for: controller) { isSynced(controller) }
        }
    }
}
