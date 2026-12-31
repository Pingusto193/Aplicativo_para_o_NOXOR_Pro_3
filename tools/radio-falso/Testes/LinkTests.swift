import BandProtocol
import CoreBluetooth
import Foundation
import Testing

@testable import BandBluetooth

/// A imitação guarda o que há em volta em uma variável global: nada aqui roda em paralelo.
@Suite("Código real do rádio, sobre um Core Bluetooth falso", .serialized)
enum RadioTests {}

func bandTable() -> [CBService] {
    [
        CBService(
            "180A",
            [CBCharacteristic("2A26", .read, value: "FALSA_1.0"), CBCharacteristic("2A27", .read, value: "FALSA_V1")]),
        CBService(
            QCGATT.commandService,
            [
                CBCharacteristic(QCGATT.commandWrite, [.write, .writeWithoutResponse]),
                CBCharacteristic(QCGATT.commandNotify, .notify),
            ]),
        CBService(
            QCGATT.bulkService,
            [
                CBCharacteristic(QCGATT.bulkWrite, [.write, .writeWithoutResponse]),
                CBCharacteristic(QCGATT.bulkNotify, .notify),
            ]),
    ]
}

extension RadioTests {
    @MainActor
    @Suite("Conexão e canal", .timeLimit(.minutes(1)))
    struct Link {
        /// Responde só à bateria: 64%.
        let band: CBPeripheral = {
            let band = CBPeripheral(name: "H59 falsa", table: bandTable)
            band.onWrite = { band, write in
                guard write.bytes.first == 0x03 else { return }
                band.notify(QCGATT.commandNotify, QCFrame(command: 0x03, payload: [64, 0]).bytes)
            }
            return band
        }()

        private func start(restored: Bool = false) async throws -> (CoreBluetoothCentral, CBCentralManager) {
            Surroundings.current = Surroundings()
            if restored {
                Surroundings.current.restored = [band]
            } else {
                Surroundings.current.advertising = [band]
            }
            let central = CoreBluetoothCentral(restoreIdentifier: "teste")
            central.activate()
            while central.radioState != .poweredOn { try await Task.sleep(for: .milliseconds(2)) }
            return (central, try #require(CBCentralManager.latest))
        }

        private func open(_ central: CoreBluetoothCentral) async throws -> BandSession {
            let link = try await central.connect(to: band.identifier)
            let session = BandSession(link: link, timing: .testing, log: BandLog())
            _ = try await session.prepare()
            return session
        }

        private func battery(_ session: BandSession) async throws -> Int {
            try await session.perform(.battery, collecting: QCBattery.collector).level
        }

        @Test("Conecta, descobre, assina, escreve sem confirmação e recebe a resposta")
        func conversation() async throws {
            let (central, _) = try await start()
            let session = try await open(central)
            #expect(await session.deviceInformation("2A26") == "FALSA_1.0")
            #expect(try await battery(session) == 64)
            #expect(band.writes == [.init(characteristic: QCGATT.commandWrite, bytes: QCRequest.battery.bytes, type: .withoutResponse)])
        }

        @Test("Sem o aviso de fila livre, espera pouco e envia assim mesmo")
        func missingReadiness() async throws {
            let (central, _) = try await start()
            let link = try await central.connect(to: band.identifier)
            _ = try await link.discoverGATT()
            let address = GATTAddress(QCGATT.commandService, QCGATT.commandWrite)
            band.canSendWriteWithoutResponse = false

            let clock = ContinuousClock()
            let waited = try await clock.measure { try await link.write([3], to: address, withResponse: false) }
            #expect(waited > .milliseconds(900) && waited < .seconds(3))
            #expect(band.writes.count == 1)

            // Com o aviso, segue na hora.
            let next = Task { try await link.write([3], to: address, withResponse: false) }
            try await Task.sleep(for: .milliseconds(30))
            #expect(band.writes.count == 1)
            band.delegate?.peripheralIsReady(toSendWriteWithoutResponse: band)
            try await next.value
            #expect(band.writes.count == 2)
        }

        /// Descoberta (1 + 3 serviços), duas assinaturas e duas leituras.
        @Test("A lista de serviços pode mudar em qualquer passo da preparação", arguments: 1...8)
        func changeAtStep(step: Int) async throws {
            let (central, manager) = try await start()
            var requests = 0
            band.intercept = { band in
                requests += 1
                guard requests == step else { return false }
                band.changeServices()
                return true
            }
            let session = try await open(central)
            #expect(await session.deviceInformation("2A26") == "FALSA_1.0")
            #expect(await session.deviceInformation("2A27") == "FALSA_V1")
            #expect(try await battery(session) == 64)
            #expect(await session.hasChannel(.bulk))
            #expect(requests > 8)
            #expect(manager.connectRequests == 1)
        }

        @Test("Serviços que não param de mudar terminam em erro, sem travar")
        func endlessChange() async throws {
            let (central, _) = try await start()
            band.intercept = { band in
                band.changeServices()
                return true
            }
            await #expect(throws: BandSessionError.self) { _ = try await open(central) }
        }

        @Test("Serviços que mudam depois são assinados de novo na mesma conexão, e o pedido seguinte espera")
        func changeAfterDiscovery() async throws {
            let (central, manager) = try await start()
            let session = try await open(central)
            // Dois avisos seguidos geram uma descoberta só.
            band.changeServices()
            band.changeServices()
            #expect(try await battery(session) == 64)
            #expect(manager.connectRequests == 1)
        }

        @Test("Se a nova descoberta não terminar bem, a conexão cai e a sessão é avisada")
        func failedRestoration() async throws {
            let (central, _) = try await start()
            let session = try await open(central)
            band.intercept = { band in
                band.changeServices()
                return true
            }
            band.changeServices()
            await #expect(throws: BandSessionError.disconnected) { _ = try await battery(session) }
            while band.state != .disconnected { try await Task.sleep(for: .milliseconds(5)) }
        }

        @Test("Queda durante a nova descoberta não cancela a reconexão")
        func lossDuringRestoration() async throws {
            let (central, manager) = try await start()
            _ = try await open(central)
            band.changeServices()
            try await Task.sleep(for: .milliseconds(3))
            manager.lose(band)
            let again = Task { try await open(central) }
            try await Task.sleep(for: .milliseconds(50))
            #expect(manager.connectRequests == 2)
            manager.bringBack(band)
            #expect(try await battery(again.value) == 64)
        }

        @Test("Mudança em serviço que o app não usa é ignorada")
        func unrelatedChange() async throws {
            let (central, _) = try await start()
            let session = try await open(central)
            band.delegate?.peripheral(band, didModifyServices: [CBService("1805", [])])
            band.delegate?.peripheral(band, didModifyServices: [])
            #expect(try await battery(session) == 64)
        }

        @Test("Reconectar logo depois de desconectar espera o encerramento e devolve um canal novo")
        func immediateReconnection() async throws {
            let (central, _) = try await start()
            let first = try await central.connect(to: band.identifier)
            central.disconnect(from: band.identifier)
            let second = try await central.connect(to: band.identifier)
            #expect(first !== second)
            let session = BandSession(link: second, timing: .testing, log: BandLog())
            _ = try await session.prepare()
            #expect(try await battery(session) == 64)
        }

        @Test("Desistir de um pedido e pedir de novo: o aviso atrasado do primeiro não atrapalha")
        func cancelledRequest() async throws {
            let (central, manager) = try await start()
            band.isNear = false
            let first = Task { try await central.connect(to: band.identifier) }
            try await Task.sleep(for: .milliseconds(10))
            first.cancel()
            await #expect(throws: CancellationError.self) { _ = try await first.value }
            central.disconnect(from: band.identifier)

            let second = Task { try await central.connect(to: band.identifier) }
            try await Task.sleep(for: .milliseconds(60))
            manager.bringBack(band)
            #expect(try await second.value.peripheralID == band.identifier)
            #expect(band.state == .connected)
        }

        @Test("Uma queda encerra a sessão e gera um único evento")
        func linkLoss() async throws {
            let (central, manager) = try await start()
            let session = try await open(central)
            var losses = 0
            let events = Task {
                for await event in central.events { if case .disconnected = event { losses += 1 } }
            }
            manager.lose(band)
            try await Task.sleep(for: .milliseconds(30))
            events.cancel()
            #expect(losses == 1)
            await #expect(throws: BandSessionError.disconnected) { _ = try await battery(session) }
        }

        @Test("Conexão restaurada pelo iOS é usada sem pedir outra")
        func restoration() async throws {
            band.restoreConnection()
            let (central, manager) = try await start(restored: true)
            let session = try await open(central)
            #expect(try await battery(session) == 64)
            #expect(manager.connectRequests == 0)
        }
    }
}
