#if canImport(CoreBluetooth)
    @preconcurrency import CoreBluetooth
    import Foundation

    /// Conexão real com um periférico.
    @MainActor
    final class CoreBluetoothLink: NSObject, PeripheralLink {
        nonisolated let peripheralID: UUID
        nonisolated let incoming: AsyncStream<IncomingValue>

        private let continuation: AsyncStream<IncomingValue>.Continuation
        private let peripheral: CBPeripheral
        private let dropConnection: () -> Void
        private var characteristics: [GATTAddress: CBCharacteristic] = [:]
        private var subscribed: Set<GATTAddress> = []
        private var isFinished = false

        /// A pulseira avisou que a tabela de serviços mudou: as referências antigas não valem mais, e
        /// o que estava pendente nelas nunca seria respondido.
        private struct ServicesChanged: Error {}
        private var servicesChanged = false
        private var isRefreshing = false
        /// Nova descoberta em andamento. Quem precisar do canal espera terminar.
        private var restoration: Task<Void, Never>?

        private let discovery = Waiters<CBUUID?, Void>()
        private let reads = Waiters<ObjectIdentifier, [UInt8]>()
        private let subscriptions = Waiters<ObjectIdentifier, Void>()
        private let writes = Waiters<ObjectIdentifier, Void>()
        private let readiness = Waiters<UUID, Void>()

        init(peripheral: CBPeripheral, dropConnection: @escaping () -> Void) {
            self.peripheral = peripheral
            self.peripheralID = peripheral.identifier
            self.dropConnection = dropConnection
            (incoming, continuation) = AsyncStream.makeStream()
            super.init()
            peripheral.delegate = self
        }

        /// A conexão acabou: encerra o fluxo e libera quem estiver esperando.
        func finish() {
            guard !isFinished else { return }
            isFinished = true
            let error = TransportError.disconnected
            discovery.failAll(with: error)
            reads.failAll(with: error)
            subscriptions.failAll(with: error)
            writes.failAll(with: error)
            readiness.failAll(with: error)
            continuation.finish()
        }

        // MARK: PeripheralLink

        func discoverGATT() async throws -> GATTSnapshot {
            await restoration?.value
            return try await refresh()
        }

        func read(_ address: GATTAddress) async throws -> [UInt8] {
            try await withCharacteristic(address) { characteristic in
                try await self.reads.wait(for: ObjectIdentifier(characteristic)) {
                    self.peripheral.readValue(for: characteristic)
                }
            }
        }

        func subscribe(to address: GATTAddress) async throws {
            try await withCharacteristic(address) { try await self.enableNotifications($0) }
            subscribed.insert(address)
        }

        func write(_ bytes: [UInt8], to address: GATTAddress, withResponse: Bool) async throws {
            if !withResponse { try await waitForRoom() }
            try await withCharacteristic(address) { characteristic in
                guard withResponse else {
                    self.peripheral.writeValue(Data(bytes), for: characteristic, type: .withoutResponse)
                    return
                }
                try await self.writes.wait(for: ObjectIdentifier(characteristic)) {
                    self.peripheral.writeValue(Data(bytes), for: characteristic, type: .withResponse)
                }
            }
        }

        func maximumWriteLength() async -> Int {
            // O limite "com resposta" do iOS inclui escritas longas, em várias etapas, que nenhuma
            // das fontes usa com estas pulseiras.
            peripheral.maximumWriteValueLength(for: .withoutResponse)
        }

        // MARK: Descoberta

        /// Lê a tabela de serviços e refaz as assinaturas que já existiam. Se a tabela mudar no meio,
        /// recomeça com a nova.
        private func refresh() async throws -> GATTSnapshot {
            isRefreshing = true
            defer { isRefreshing = false }
            for _ in 0..<3 {
                servicesChanged = false
                do {
                    let snapshot = try await readServices()
                    for address in subscribed { try await enableNotifications(characteristic(address)) }
                    if !servicesChanged { return snapshot }
                } catch is ServicesChanged {}
            }
            throw Self.unstableServices
        }

        private func readServices() async throws -> GATTSnapshot {
            try ensureConnected()
            var table: [GATTAddress: CBCharacteristic] = [:]
            var services: [GATTSnapshot.Service] = []
            try await discovery.wait(for: nil) { peripheral.discoverServices(nil) }
            for service in peripheral.services ?? [] {
                if servicesChanged { throw ServicesChanged() }
                try await discovery.wait(for: service.uuid) {
                    peripheral.discoverCharacteristics(nil, for: service)
                }
                let serviceUUID = GATTUUID(service.uuid.uuidString)
                var found: [GATTSnapshot.Characteristic] = []
                for characteristic in service.characteristics ?? [] {
                    let uuid = GATTUUID(characteristic.uuid.uuidString)
                    table[GATTAddress(service: serviceUUID, characteristic: uuid)] = characteristic
                    found.append(.init(uuid: uuid, properties: Self.properties(characteristic.properties)))
                }
                services.append(.init(uuid: serviceUUID, characteristics: found))
            }
            characteristics = table
            return GATTSnapshot(services: services)
        }

        /// Refaz a descoberta sem derrubar a conexão. Uma pulseira que avise da mudança a cada conexão
        /// entraria em um ciclo de quedas se o app reconectasse.
        private func restoreChannels() {
            guard restoration == nil else { return }
            restoration = Task {
                do {
                    repeat {
                        try await withDeadline(.seconds(10)) { @MainActor in _ = try await self.refresh() }
                    } while servicesChanged
                } catch {
                    if !isFinished { dropConnection() }
                }
                restoration = nil
            }
        }

        // MARK: Apoio

        private static let unstableServices = TransportError.operationFailed(
            "a lista de serviços da pulseira não para de mudar")

        /// Executa a operação sobre a característica atual. Se a tabela de serviços mudar no meio,
        /// espera a nova e repete.
        private func withCharacteristic<T>(
            _ address: GATTAddress, _ operation: @MainActor (CBCharacteristic) async throws -> T
        ) async throws -> T {
            for _ in 0..<3 {
                await restoration?.value
                do {
                    return try await operation(characteristic(address))
                } catch is ServicesChanged {}
            }
            throw Self.unstableServices
        }

        private func enableNotifications(_ characteristic: CBCharacteristic) async throws {
            if servicesChanged { throw ServicesChanged() }
            if characteristic.isNotifying { return }
            try await subscriptions.wait(for: ObjectIdentifier(characteristic)) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }

        /// O iOS avisa quando a fila de saída tem espaço, mas nem sempre: por exemplo, logo depois de
        /// uma conexão restaurada. Espera pouco e segue assim mesmo; na pior hipótese o pedido se
        /// perde e a sessão percebe pela falta de resposta.
        private func waitForRoom() async throws {
            guard !peripheral.canSendWriteWithoutResponse else { return }
            let readiness = readiness
            let id = peripheralID
            try? await withDeadline(.seconds(1)) { @MainActor in try await readiness.wait(for: id) {} }
            try Task.checkCancellation()
        }

        private func ensureConnected() throws {
            guard !isFinished, peripheral.state == .connected else { throw TransportError.disconnected }
        }

        private func characteristic(_ address: GATTAddress) throws -> CBCharacteristic {
            try ensureConnected()
            guard let characteristic = characteristics[address] else {
                throw TransportError.characteristicNotFound(address.characteristic)
            }
            return characteristic
        }

        private static func properties(_ value: CBCharacteristicProperties) -> CharacteristicProperties {
            var result: CharacteristicProperties = []
            if value.contains(.read) { result.insert(.read) }
            if value.contains(.write) { result.insert(.write) }
            if value.contains(.writeWithoutResponse) { result.insert(.writeWithoutResponse) }
            if value.contains(.notify) { result.insert(.notify) }
            if value.contains(.indicate) { result.insert(.indicate) }
            return result
        }

        private static func result(_ error: (any Error)?) -> Result<Void, any Error> {
            error.map { .failure(TransportError.operationFailed($0.localizedDescription)) } ?? .success(())
        }
    }

    extension CoreBluetoothLink: @preconcurrency CBPeripheralDelegate {
        func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
            discovery.resolve(nil, with: Self.result(error))
        }

        func peripheral(
            _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
            error: (any Error)?
        ) {
            discovery.resolve(service.uuid, with: Self.result(error))
        }

        func peripheral(
            _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
            error: (any Error)?
        ) {
            subscriptions.resolve(ObjectIdentifier(characteristic), with: Self.result(error))
        }

        func peripheral(
            _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
            error: (any Error)?
        ) {
            let bytes = characteristic.value.map { [UInt8]($0) } ?? []
            let key = ObjectIdentifier(characteristic)
            // O mesmo retorno serve para leitura e para notificação.
            if reads.isWaiting(for: key) {
                reads.resolve(key, with: Self.result(error).map { bytes })
            } else if error == nil {
                continuation.yield(
                    IncomingValue(characteristic: GATTUUID(characteristic.uuid.uuidString), bytes: bytes))
            }
        }

        func peripheral(
            _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
            error: (any Error)?
        ) {
            writes.resolve(ObjectIdentifier(characteristic), with: Self.result(error))
        }

        func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
            readiness.resolve(peripheralID, with: .success(()))
        }

        func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
            let invalidated = Set(invalidatedServices.map { GATTUUID($0.uuid.uuidString) })
            guard isRefreshing || characteristics.keys.contains(where: { invalidated.contains($0.service) })
            else { return }
            servicesChanged = true
            let error = ServicesChanged()
            discovery.failAll(with: error)
            subscriptions.failAll(with: error)
            reads.failAll(with: error)
            writes.failAll(with: error)
            // Uma descoberta em andamento percebe a mudança e recomeça sozinha.
            if !isRefreshing { restoreChannels() }
        }
    }
#endif
