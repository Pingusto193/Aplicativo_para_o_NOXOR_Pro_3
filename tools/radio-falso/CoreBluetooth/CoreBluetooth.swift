// Imitação mínima do Core Bluetooth, só para compilar e exercitar no Linux o código do app que fala
// com ele. Nada aqui entra no aplicativo. Os nomes públicos são os da Apple; o que está marcado como
// "controle do teste" existe só aqui.
//
// Reproduz o comportamento documentado que mais causa erros: retornos assíncronos na fila principal,
// conexão que demora a encerrar, pedido de conexão que espera a pulseira aparecer, aviso atrasado e
// tabela de serviços que muda no meio do caminho.

import Foundation

public let CBCentralManagerOptionShowPowerAlertKey = "power"
public let CBCentralManagerOptionRestoreIdentifierKey = "restore"
public let CBCentralManagerScanOptionAllowDuplicatesKey = "duplicates"
public let CBCentralManagerRestoredStatePeripheralsKey = "peripherals"
public let CBAdvertisementDataServiceUUIDsKey = "services"
public let CBAdvertisementDataLocalNameKey = "name"
public let CBAdvertisementDataIsConnectable = "connectable"

func later(_ seconds: Double, _ work: @escaping () -> Void) {
    nonisolated(unsafe) let work = work
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { work() }
}

// MARK: - Atributos

public final class CBUUID: NSObject {
    public let uuidString: String
    public init(string: String) { uuidString = string.uppercased() }
    public override var hash: Int { uuidString.hashValue }
    public override func isEqual(_ object: Any?) -> Bool { (object as? CBUUID)?.uuidString == uuidString }
}

public struct CBCharacteristicProperties: OptionSet {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let read = CBCharacteristicProperties(rawValue: 0x02)
    public static let writeWithoutResponse = CBCharacteristicProperties(rawValue: 0x04)
    public static let write = CBCharacteristicProperties(rawValue: 0x08)
    public static let notify = CBCharacteristicProperties(rawValue: 0x10)
    public static let indicate = CBCharacteristicProperties(rawValue: 0x20)
}

open class CBAttribute: NSObject {
    public let uuid: CBUUID
    /// Controle do teste: a referência deixou de valer depois de uma mudança de serviços.
    public var isStale = false
    init(_ uuid: String) { self.uuid = CBUUID(string: uuid) }
}

public final class CBCharacteristic: CBAttribute {
    public let properties: CBCharacteristicProperties
    public var value: Data?
    public fileprivate(set) var isNotifying = false

    public init(_ uuid: String, _ properties: CBCharacteristicProperties, value: String? = nil) {
        self.properties = properties
        self.value = value.map { Data($0.utf8) }
        super.init(uuid)
    }
}

public final class CBService: CBAttribute {
    /// Vazio até a descoberta, como no sistema real.
    public fileprivate(set) var characteristics: [CBCharacteristic]?
    fileprivate let hidden: [CBCharacteristic]

    public init(_ uuid: String, _ characteristics: [CBCharacteristic]) {
        hidden = characteristics
        super.init(uuid)
    }
}

// MARK: - Periférico

public enum CBCharacteristicWriteType: Int { case withResponse, withoutResponse }
public enum CBPeripheralState: Int { case disconnected, connecting, connected, disconnecting }

public protocol CBPeripheralDelegate: NSObjectProtocol {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?)
    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?)
    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?)
    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?)
    func peripheral(
        _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?)
    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral)
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService])
}

public final class CBPeripheral: NSObject {
    public weak var delegate: (any CBPeripheralDelegate)?
    public let identifier = UUID()
    public let name: String?
    public internal(set) var state: CBPeripheralState = .disconnected
    public private(set) var services: [CBService]?

    // Controles do teste.
    public struct Write: Equatable {
        public let characteristic: String
        public let bytes: [UInt8]
        public let type: CBCharacteristicWriteType

        public init(characteristic: String, bytes: [UInt8], type: CBCharacteristicWriteType) {
            self.characteristic = characteristic
            self.bytes = bytes
            self.type = type
        }
    }
    public var canSendWriteWithoutResponse = true
    public var isNear = true
    public private(set) var writes: [Write] = []
    public var onWrite: ((CBPeripheral, Write) -> Void)?
    /// Chamado a cada descoberta, leitura ou assinatura. Devolver `true` engole o pedido.
    public var intercept: ((CBPeripheral) -> Bool)?
    private let table: () -> [CBService]

    public init(name: String?, table: @escaping () -> [CBService]) {
        self.name = name
        self.table = table
    }

    public func discoverServices(_ uuids: [CBUUID]?) {
        guard state == .connected else { return }
        later(0.002) { [self] in
            if intercept?(self) == true { return }
            services = table()
            delegate?.peripheral(self, didDiscoverServices: nil)
        }
    }

    public func discoverCharacteristics(_ uuids: [CBUUID]?, for service: CBService) {
        guard state == .connected, !service.isStale else { return }
        later(0.002) { [self] in
            if intercept?(self) == true || service.isStale { return }
            service.characteristics = service.hidden
            delegate?.peripheral(self, didDiscoverCharacteristicsFor: service, error: nil)
        }
    }

    public func readValue(for characteristic: CBCharacteristic) {
        guard state == .connected, !characteristic.isStale else { return }
        later(0.002) { [self] in
            if intercept?(self) == true || characteristic.isStale { return }
            delegate?.peripheral(self, didUpdateValueFor: characteristic, error: nil)
        }
    }

    public func setNotifyValue(_ enabled: Bool, for characteristic: CBCharacteristic) {
        guard state == .connected, !characteristic.isStale else { return }
        later(0.002) { [self] in
            if intercept?(self) == true || characteristic.isStale { return }
            characteristic.isNotifying = enabled
            delegate?.peripheral(self, didUpdateNotificationStateFor: characteristic, error: nil)
        }
    }

    public func writeValue(_ data: Data, for characteristic: CBCharacteristic, type: CBCharacteristicWriteType) {
        guard state == .connected, !characteristic.isStale else { return }
        let write = Write(characteristic: characteristic.uuid.uuidString, bytes: [UInt8](data), type: type)
        writes.append(write)
        later(0.002) { [self] in
            if type == .withResponse { delegate?.peripheral(self, didWriteValueFor: characteristic, error: nil) }
            onWrite?(self, write)
        }
    }

    public func maximumWriteValueLength(for type: CBCharacteristicWriteType) -> Int {
        type == .withResponse ? 512 : 244
    }

    /// Controle do teste: a pulseira envia um pacote. Só chega a quem assinou.
    public func notify(_ uuid: String, _ bytes: [UInt8]) {
        guard state == .connected else { return }
        for characteristic in (services ?? []).flatMap({ $0.characteristics ?? [] })
        where characteristic.uuid == CBUUID(string: uuid) && characteristic.isNotifying {
            characteristic.value = Data(bytes)
            delegate?.peripheral(self, didUpdateValueFor: characteristic, error: nil)
        }
    }

    /// Controle do teste: a tabela de serviços mudou e as referências antigas morreram.
    public func changeServices() {
        guard state == .connected else { return }
        let old = services ?? []
        for service in old {
            service.isStale = true
            for characteristic in service.characteristics ?? [] { characteristic.isStale = true }
        }
        services = nil
        delegate?.peripheral(self, didModifyServices: old)
    }

    /// Controle do teste: conexão que o iOS manteve enquanto o app estava fechado.
    public func restoreConnection() {
        state = .connected
        services = table()
    }

    /// Controle do teste: o pedido de conexão ficou com o iOS enquanto o app estava fechado.
    public func restorePendingConnection() { state = .connecting }
}

// MARK: - Central

public enum CBManagerState: Int { case unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn }

open class CBManager: NSObject {
    public fileprivate(set) var state: CBManagerState = .unknown
}

public protocol CBCentralManagerDelegate: NSObjectProtocol {
    func centralManagerDidUpdateState(_ central: CBCentralManager)
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any])
    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any],
        rssi RSSI: NSNumber)
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral)
    func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?)
    func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?)
}

/// Controle do teste: o que existe em volta do iPhone.
public struct Surroundings {
    public var advertising: [CBPeripheral] = []
    /// Conectadas ao iPhone por outro app; não se anunciam.
    public var connectedToPhone: [CBPeripheral] = []
    public var restored: [CBPeripheral] = []
    public init() {}

    nonisolated(unsafe) public static var current = Surroundings()
}

public final class CBCentralManager: CBManager {
    public weak var delegate: (any CBCentralManagerDelegate)?
    public private(set) var isScanning = false

    // Controles do teste.
    nonisolated(unsafe) public static var latest: CBCentralManager?
    public private(set) var connectRequests = 0
    public var closingTime = 0.02
    private var pending: [CBPeripheral] = []

    public init(delegate: (any CBCentralManagerDelegate)?, queue: DispatchQueue?, options: [String: Any]? = nil) {
        self.delegate = delegate
        super.init()
        Self.latest = self
        later(0.002) { [self] in
            let restored = Surroundings.current.restored
            if options?[CBCentralManagerOptionRestoreIdentifierKey] != nil, !restored.isEmpty {
                pending = restored.filter { $0.state == .connecting }
                self.delegate?.centralManager(
                    self, willRestoreState: [CBCentralManagerRestoredStatePeripheralsKey: restored])
            }
            setRadio(.poweredOn)
            // O iOS reabre o app justamente porque a conexão pendente foi feita: o aviso vem logo atrás.
            for peripheral in pending where peripheral.isNear { complete(peripheral) }
        }
    }

    private var everyone: [CBPeripheral] {
        let around = Surroundings.current
        return around.advertising + around.connectedToPhone + around.restored
    }

    public func scanForPeripherals(withServices: [CBUUID]?, options: [String: Any]?) {
        isScanning = true
        later(0.005) { [self] in
            for peripheral in Surroundings.current.advertising where peripheral.isNear && peripheral.state == .disconnected {
                delegate?.centralManager(self, didDiscover: peripheral, advertisementData: [:], rssi: -50)
            }
        }
    }

    public func stopScan() { isScanning = false }

    public func retrieveConnectedPeripherals(withServices: [CBUUID]) -> [CBPeripheral] {
        Surroundings.current.connectedToPhone
    }

    public func retrievePeripherals(withIdentifiers identifiers: [UUID]) -> [CBPeripheral] {
        everyone.filter { identifiers.contains($0.identifier) }
    }

    /// O pedido fica pendente, sem prazo, até a pulseira aparecer.
    public func connect(_ peripheral: CBPeripheral, options: [String: Any]? = nil) {
        connectRequests += 1
        // Um pedido feito durante o encerramento se perde com ele.
        guard state == .poweredOn, peripheral.state == .disconnected else { return }
        peripheral.state = .connecting
        pending.append(peripheral)
        completePending()
    }

    public func cancelPeripheralConnection(_ peripheral: CBPeripheral) {
        guard peripheral.state != .disconnected else { return }
        pending.removeAll { $0 === peripheral }
        peripheral.state = .disconnecting
        later(closingTime) { [self] in
            guard peripheral.state == .disconnecting else { return }
            peripheral.state = .disconnected
            delegate?.centralManager(self, didDisconnectPeripheral: peripheral, error: nil)
        }
    }

    private func completePending() {
        for peripheral in pending where peripheral.isNear {
            later(0.005) { [self] in complete(peripheral) }
        }
    }

    private func complete(_ peripheral: CBPeripheral) {
        guard pending.contains(where: { $0 === peripheral }) else { return }
        pending.removeAll { $0 === peripheral }
        peripheral.state = .connected
        delegate?.centralManager(self, didConnect: peripheral)
    }

    // MARK: Controles do teste

    public func setRadio(_ newState: CBManagerState) {
        state = newState
        if newState != .poweredOn {
            pending.removeAll()
            for peripheral in everyone { peripheral.state = .disconnected }
        }
        delegate?.centralManagerDidUpdateState(self)
    }

    /// A pulseira saiu do alcance.
    public func lose(_ peripheral: CBPeripheral) {
        struct Lost: Error {}
        peripheral.isNear = false
        // Um pedido de conexão ainda pendente continua valendo.
        guard peripheral.state == .connected || peripheral.state == .disconnecting else { return }
        peripheral.state = .disconnected
        delegate?.centralManager(self, didDisconnectPeripheral: peripheral, error: Lost())
    }

    public func bringBack(_ peripheral: CBPeripheral) {
        peripheral.isNear = true
        completePending()
    }
}
