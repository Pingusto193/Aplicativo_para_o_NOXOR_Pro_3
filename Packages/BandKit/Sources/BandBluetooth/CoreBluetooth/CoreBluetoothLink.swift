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
        private let onServicesInvalidated: () -> Void
        private var characteristics: [GATTAddress: CBCharacteristic] = [:]
        private var isFinished = false

        private let discovery = Waiters<CBUUID?, Void>()
        private let reads = Waiters<ObjectIdentifier, [UInt8]>()
        private let subscriptions = Waiters<ObjectIdentifier, Void>()
        private let writes = Waiters<ObjectIdentifier, Void>()
        private let readiness = Waiters<UUID, Void>()

        init(peripheral: CBPeripheral, onServicesInvalidated: @escaping () -> Void) {
            self.peripheral = peripheral
            self.peripheralID = peripheral.identifier
            self.onServicesInvalidated = onServicesInvalidated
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
            try ensureConnected()
            try await discovery.wait(for: nil) { peripheral.discoverServices(nil) }
            var services: [GATTSnapshot.Service] = []
            for service in peripheral.services ?? [] {
                try await discovery.wait(for: service.uuid) {
                    peripheral.discoverCharacteristics(nil, for: service)
                }
                let serviceUUID = GATTUUID(service.uuid.uuidString)
                var found: [GATTSnapshot.Characteristic] = []
                for characteristic in service.characteristics ?? [] {
                    let uuid = GATTUUID(characteristic.uuid.uuidString)
                    characteristics[GATTAddress(service: serviceUUID, characteristic: uuid)] = characteristic
                    found.append(.init(uuid: uuid, properties: Self.properties(characteristic.properties)))
                }
                services.append(.init(uuid: serviceUUID, characteristics: found))
            }
            return GATTSnapshot(services: services)
        }

        func read(_ address: GATTAddress) async throws -> [UInt8] {
            let characteristic = try characteristic(address)
            return try await reads.wait(for: ObjectIdentifier(characteristic)) {
                peripheral.readValue(for: characteristic)
            }
        }

        func subscribe(to address: GATTAddress) async throws {
            let characteristic = try characteristic(address)
            if characteristic.isNotifying { return }
            try await subscriptions.wait(for: ObjectIdentifier(characteristic)) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }

        func write(_ bytes: [UInt8], to address: GATTAddress, withResponse: Bool) async throws {
            let characteristic = try characteristic(address)
            if withResponse {
                try await writes.wait(for: ObjectIdentifier(characteristic)) {
                    peripheral.writeValue(Data(bytes), for: characteristic, type: .withResponse)
                }
            } else {
                if !peripheral.canSendWriteWithoutResponse {
                    try await readiness.wait(for: peripheralID) {}
                }
                peripheral.writeValue(Data(bytes), for: characteristic, type: .withoutResponse)
            }
        }

        func maximumWriteLength(withResponse: Bool) async -> Int {
            peripheral.maximumWriteValueLength(for: withResponse ? .withResponse : .withoutResponse)
        }

        // MARK: Apoio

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
            // A tabela de serviços mudou: as características guardadas não valem mais. Cair e
            // reconectar refaz a descoberta pelo caminho normal.
            onServicesInvalidated()
        }
    }
#endif
