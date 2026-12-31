#if canImport(CoreBluetooth)
    import BandProtocol
    @preconcurrency import CoreBluetooth
    import Foundation

    /// Rádio real do iPhone.
    ///
    /// Os retornos do Core Bluetooth chegam na fila principal, por isso a classe inteira vive no
    /// `MainActor`: não há acesso concorrente ao estado.
    @MainActor
    public final class CoreBluetoothCentral: NSObject, BluetoothCentral {
        public private(set) var radioState: RadioState = .unknown
        public let events: AsyncStream<CentralEvent>

        private let continuation: AsyncStream<CentralEvent>.Continuation
        private let restoreIdentifier: String?
        private var manager: CBCentralManager?
        /// O Core Bluetooth não retém os periféricos: sem esta referência a conexão se perde.
        private var peripherals: [UUID: CBPeripheral] = [:]
        private var links: [UUID: CoreBluetoothLink] = [:]
        private let connections = Waiters<UUID, CoreBluetoothLink>()
        /// Conexões que o app mandou encerrar e que o iOS ainda não confirmou.
        private var closing: Set<UUID> = []
        private let closings = Waiters<UUID, Void>()
        /// Devolvidas pelo iOS ao reabrir o app, enquanto ninguém as pede.
        private var unclaimed: Set<UUID> = []
        private var lastReport: [UUID: Date] = [:]

        /// - Parameter restoreIdentifier: permite ao iOS relançar o app em segundo plano quando a
        ///   pulseira reaparecer ou enviar algo. Precisa ser o mesmo em todas as execuções.
        public init(restoreIdentifier: String?) {
            self.restoreIdentifier = restoreIdentifier
            (events, continuation) = AsyncStream.makeStream()
            super.init()
        }

        deinit { continuation.finish() }

        public func activate() {
            guard manager == nil else { return }
            var options: [String: Any] = [CBCentralManagerOptionShowPowerAlertKey: false]
            #if os(iOS)
                if let restoreIdentifier {
                    options[CBCentralManagerOptionRestoreIdentifierKey] = restoreIdentifier
                }
            #endif
            manager = CBCentralManager(delegate: self, queue: .main, options: options)
        }

        public func startScan() {
            guard let manager, manager.state == .poweredOn else { return }
            lastReport.removeAll()
            // Sem filtro de serviço: ainda não se sabe o que a NOXOR Pro 3 anuncia. As repetições
            // mantêm a intensidade do sinal atualizada, e são limitadas em `didDiscover`.
            manager.scanForPeripherals(
                withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        }

        public func stopScan() {
            guard let manager, manager.isScanning else { return }
            manager.stopScan()
        }

        public func peripheralsConnectedToPhone() -> [DiscoveredPeripheral] {
            guard let manager, manager.state == .poweredOn else { return [] }
            let services = [QCGATT.commandService, QCGATT.bulkService, "180A"].map(CBUUID.init(string:))
            return manager.retrieveConnectedPeripherals(withServices: services).map { peripheral in
                peripherals[peripheral.identifier] = peripheral
                return DiscoveredPeripheral(
                    id: peripheral.identifier, name: peripheral.name, rssi: nil, isConnectedToPhone: true,
                    lastSeen: Date())
            }
        }

        public func connect(to id: UUID) async throws -> any PeripheralLink {
            guard let manager, manager.state == .poweredOn else { throw TransportError.bluetoothUnavailable }
            guard
                let peripheral = peripherals[id]
                    ?? manager.retrievePeripherals(withIdentifiers: [id]).first
            else { throw TransportError.peripheralNotFound }
            peripherals[id] = peripheral
            unclaimed.remove(id)

            // Pedir outra conexão agora devolveria um canal que está acabando.
            if closing.contains(id) { try await closings.wait(for: id) {} }

            // Conexão devolvida pelo iOS na restauração de estado.
            if peripheral.state == .connected { return link(for: peripheral) }
            return try await connections.wait(for: id) { manager.connect(peripheral) }
        }

        public func disconnect(from id: UUID) {
            guard let manager, let peripheral = peripherals[id] else { return }
            unclaimed.remove(id)
            if links[id] != nil { closing.insert(id) }
            if peripheral.state != .disconnected { manager.cancelPeripheralConnection(peripheral) }
        }

        private func link(for peripheral: CBPeripheral) -> CoreBluetoothLink {
            if let link = links[peripheral.identifier] { return link }
            let link = CoreBluetoothLink(peripheral: peripheral) { [weak self] in
                self?.manager?.cancelPeripheralConnection(peripheral)
            }
            links[peripheral.identifier] = link
            return link
        }

        private static func radioState(_ state: CBManagerState) -> RadioState {
            switch state {
            case .poweredOn: .poweredOn
            case .poweredOff: .poweredOff
            case .unauthorized: .unauthorized
            case .unsupported: .unsupported
            case .resetting: .resetting
            case .unknown: .unknown
            @unknown default: .unknown
            }
        }
    }

    extension CoreBluetoothCentral: @preconcurrency CBCentralManagerDelegate {
        #if os(iOS)
            public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
                let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
                for peripheral in restored { peripherals[peripheral.identifier] = peripheral }
                unclaimed = Set(restored.map(\.identifier))
                if !restored.isEmpty { continuation.yield(.restored(restored.map(\.identifier))) }
            }
        #endif

        public func centralManagerDidUpdateState(_ central: CBCentralManager) {
            radioState = Self.radioState(central.state)
            if radioState != .poweredOn {
                // Com o rádio desligado o iOS derruba tudo sem avisar periférico por periférico.
                connections.failAll(with: TransportError.bluetoothUnavailable)
                closings.failAll(with: TransportError.bluetoothUnavailable)
                closing.removeAll()
                unclaimed.removeAll()
                for link in links.values { link.finish() }
                links.removeAll()
                // As referências antigas podem perder a validade; `connect` busca outra pelo identificador.
                peripherals.removeAll()
            }
            continuation.yield(.radioChanged(radioState))
        }

        public func centralManager(
            _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
            advertisementData: [String: Any], rssi RSSI: NSNumber
        ) {
            let id = peripheral.identifier
            peripherals[id] = peripheral
            let now = Date()
            if let last = lastReport[id], now.timeIntervalSince(last) < 1 { return }
            lastReport[id] = now

            let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
            let strength = RSSI.intValue
            continuation.yield(
                .discovered(
                    DiscoveredPeripheral(
                        id: id,
                        name: advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name,
                        // 127 é o código do Core Bluetooth para "sinal indisponível".
                        rssi: strength == 127 ? nil : strength,
                        advertisedServices: services.map { GATTUUID($0.uuidString) },
                        isConnectable: (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?
                            .boolValue ?? true,
                        lastSeen: now)))
        }

        public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
            let id = peripheral.identifier
            let link = link(for: peripheral)
            if connections.resolve(id, with: .success(link)) { return }
            // O iOS reabriu o app porque a pulseira voltou, e avisa antes de o app pedir a conexão:
            // ela fica guardada até lá.
            if unclaimed.contains(id) { return }
            // Ninguém mais espera por esta conexão (a pessoa cancelou no último instante).
            links[id] = nil
            central.cancelPeripheralConnection(peripheral)
        }

        public func centralManager(
            _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?
        ) {
            let reason = error?.localizedDescription ?? "motivo não informado"
            connections.resolve(
                peripheral.identifier, with: .failure(TransportError.connectionFailed(reason)))
        }

        public func centralManager(
            _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
            error: (any Error)?
        ) {
            let id = peripheral.identifier
            links.removeValue(forKey: id)?.finish()
            if closing.remove(id) != nil {
                while closings.resolve(id, with: .success(())) {}
                return
            }
            if connections.isWaiting(for: id) {
                // Aviso atrasado de uma conexão anterior: já há um pedido novo em andamento, que não
                // deve falhar por causa dela. Repetir o pedido é inofensivo.
                central.connect(peripheral)
                return
            }
            continuation.yield(.disconnected(id, message: error?.localizedDescription))
        }
    }
#endif
