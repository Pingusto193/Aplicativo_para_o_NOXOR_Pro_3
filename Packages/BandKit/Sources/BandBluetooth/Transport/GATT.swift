import BandProtocol
import Foundation

/// UUID de serviço ou característica, em forma canônica (16 bits quando possível).
/// Existe para que nada fora da implementação Core Bluetooth dependa de `CBUUID`.
public struct GATTUUID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let text: String

    public init(_ text: String) {
        let upper = text.uppercased()
        if upper.count == 36, upper.hasPrefix("0000"),
            upper.hasSuffix("-0000-1000-8000-00805F9B34FB")
        {
            self.text = String(upper.dropFirst(4).prefix(4))
        } else {
            self.text = upper
        }
    }

    public var description: String { text }

    /// Nome em português para os identificadores conhecidos.
    public var knownName: String? { Self.names[self] }

    private static let names: [GATTUUID: String] = [
        GATTUUID(QCGATT.commandService): "Canal de comandos (família QC)",
        GATTUUID(QCGATT.commandWrite): "Envio de comandos",
        GATTUUID(QCGATT.commandNotify): "Respostas",
        GATTUUID(QCGATT.bulkService): "Canal detalhado (família QC)",
        GATTUUID(QCGATT.bulkWrite): "Envio detalhado",
        GATTUUID(QCGATT.bulkNotify): "Respostas detalhadas",
        GATTUUID("1800"): "Acesso genérico",
        GATTUUID("1801"): "Atributo genérico",
        GATTUUID("180A"): "Informações do dispositivo",
        GATTUUID("180D"): "Frequência cardíaca (padrão)",
        GATTUUID("180F"): "Bateria (padrão)",
        GATTUUID("1812"): "Dispositivo de entrada",
        GATTUUID("FEE7"): "Serviço Tencent (uso desconhecido)",
        GATTUUID("2A19"): "Nível de bateria",
        GATTUUID("2A23"): "Identificador do sistema",
        GATTUUID("2A24"): "Modelo",
        GATTUUID("2A25"): "Número de série",
        GATTUUID("2A26"): "Firmware",
        GATTUUID("2A27"): "Hardware",
        GATTUUID("2A28"): "Software",
        GATTUUID("2A29"): "Fabricante",
        GATTUUID("2A37"): "Medição de frequência cardíaca",
    ]
}

public struct CharacteristicProperties: OptionSet, Hashable, Sendable, Codable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let read = CharacteristicProperties(rawValue: 1 << 0)
    public static let write = CharacteristicProperties(rawValue: 1 << 1)
    public static let writeWithoutResponse = CharacteristicProperties(rawValue: 1 << 2)
    public static let notify = CharacteristicProperties(rawValue: 1 << 3)
    public static let indicate = CharacteristicProperties(rawValue: 1 << 4)

    public var labels: [String] {
        var result: [String] = []
        if contains(.read) { result.append("ler") }
        if contains(.write) { result.append("escrever") }
        if contains(.writeWithoutResponse) { result.append("escrever sem resposta") }
        if contains(.notify) { result.append("notificar") }
        if contains(.indicate) { result.append("indicar") }
        return result
    }
}

/// Endereço completo de uma característica.
public struct GATTAddress: Hashable, Sendable, Codable {
    public let service: GATTUUID
    public let characteristic: GATTUUID

    public init(service: GATTUUID, characteristic: GATTUUID) {
        self.service = service
        self.characteristic = characteristic
    }

    public init(_ service: String, _ characteristic: String) {
        self.init(service: GATTUUID(service), characteristic: GATTUUID(characteristic))
    }
}

/// Fotografia dos serviços de um periférico, tirada na conexão.
public struct GATTSnapshot: Hashable, Sendable, Codable {
    public struct Characteristic: Hashable, Sendable, Codable, Identifiable {
        public var id: GATTUUID { uuid }
        public let uuid: GATTUUID
        public let properties: CharacteristicProperties

        public init(uuid: GATTUUID, properties: CharacteristicProperties) {
            self.uuid = uuid
            self.properties = properties
        }
    }

    public struct Service: Hashable, Sendable, Codable, Identifiable {
        public var id: GATTUUID { uuid }
        public let uuid: GATTUUID
        public let characteristics: [Characteristic]

        public init(uuid: GATTUUID, characteristics: [Characteristic]) {
            self.uuid = uuid
            self.characteristics = characteristics
        }
    }

    public let services: [Service]

    public init(services: [Service]) { self.services = services }

    public func properties(of address: GATTAddress) -> CharacteristicProperties? {
        services.first { $0.uuid == address.service }?
            .characteristics.first { $0.uuid == address.characteristic }?.properties
    }

    public func contains(service: GATTUUID) -> Bool {
        services.contains { $0.uuid == service }
    }
}

// MARK: - Contratos de transporte

/// Situação do rádio Bluetooth do iPhone.
public enum RadioState: String, Sendable, Codable {
    case unknown
    case resetting
    case unsupported
    case unauthorized
    case poweredOff
    case poweredOn
}

/// Um dispositivo visto na busca. O nome serve só para exibição: compatibilidade é decidida
/// pelos serviços e pelas respostas (`CompatibilityEvaluator`).
public struct DiscoveredPeripheral: Hashable, Sendable, Identifiable {
    public let id: UUID
    public var name: String?
    /// Intensidade do sinal em dBm. `nil` quando já estava conectado ao iPhone.
    public var rssi: Int?
    public var advertisedServices: [GATTUUID]
    public var isConnectable: Bool
    /// Já conectado ao iPhone por outro app (por exemplo, o QWatch Pro).
    public var isConnectedToPhone: Bool
    public var lastSeen: Date

    public init(
        id: UUID, name: String?, rssi: Int?, advertisedServices: [GATTUUID] = [],
        isConnectable: Bool = true, isConnectedToPhone: Bool = false, lastSeen: Date
    ) {
        self.id = id
        self.name = name
        self.rssi = rssi
        self.advertisedServices = advertisedServices
        self.isConnectable = isConnectable
        self.isConnectedToPhone = isConnectedToPhone
        self.lastSeen = lastSeen
    }

    /// Indício de que vale a pena testar. Não é prova de compatibilidade.
    public var hint: Hint {
        let family = [GATTUUID(QCGATT.commandService), GATTUUID(QCGATT.bulkService)]
        if advertisedServices.contains(where: family.contains) { return .likely }
        let lowered = (name ?? "").lowercased()
        if lowered.contains("noxor") || lowered.hasPrefix("h59") || lowered.hasPrefix("hk50") {
            return .likely
        }
        return isConnectedToPhone ? .possible : .unknown
    }

    public enum Hint: Int, Sendable, Comparable {
        case unknown, possible, likely
        public static func < (lhs: Hint, rhs: Hint) -> Bool { lhs.rawValue < rhs.rawValue }
    }
}

public struct IncomingValue: Hashable, Sendable {
    public let characteristic: GATTUUID
    public let bytes: [UInt8]

    public init(characteristic: GATTUUID, bytes: [UInt8]) {
        self.characteristic = characteristic
        self.bytes = bytes
    }
}

/// Conexão ativa com um periférico. A implementação real usa Core Bluetooth; a dos testes
/// e da demonstração é uma pulseira simulada.
public protocol PeripheralLink: AnyObject, Sendable {
    nonisolated var peripheralID: UUID { get }
    /// Notificações recebidas. Termina quando a conexão cai. Um único consumidor.
    nonisolated var incoming: AsyncStream<IncomingValue> { get }

    func discoverGATT() async throws -> GATTSnapshot
    func read(_ address: GATTAddress) async throws -> [UInt8]
    func subscribe(to address: GATTAddress) async throws
    func write(_ bytes: [UInt8], to address: GATTAddress, withResponse: Bool) async throws
    /// Maior escrita que cabe em um só pacote do rádio.
    func maximumWriteLength() async -> Int
}

public enum CentralEvent: Sendable, Equatable {
    case radioChanged(RadioState)
    case discovered(DiscoveredPeripheral)
    /// O iOS relançou o app e devolveu conexões que estavam em andamento.
    case restored([UUID])
    /// A conexão caiu sem o app pedir. Um `disconnect(from:)` não gera este evento.
    case disconnected(UUID, message: String?)
}

/// O rádio do iPhone visto pelo app.
@MainActor
public protocol BluetoothCentral: AnyObject, Sendable {
    var radioState: RadioState { get }
    /// Um único consumidor (`BandController`).
    var events: AsyncStream<CentralEvent> { get }

    /// Liga o acesso ao Bluetooth. É aqui que o iOS pede a permissão, na primeira vez.
    func activate()
    func startScan()
    func stopScan()
    /// Pulseiras já conectadas ao iPhone por outro app; elas não aparecem na busca.
    func peripheralsConnectedToPhone() -> [DiscoveredPeripheral]
    /// Aguarda até a pulseira aparecer; cancele a tarefa para desistir. Se a conexão anterior com
    /// ela ainda estiver sendo encerrada, espera terminar: cada chamada devolve um canal novo.
    func connect(to id: UUID) async throws -> any PeripheralLink
    /// Encerra a conexão, ou desiste de esperar por ela.
    func disconnect(from id: UUID)
}

public enum TransportError: Error, Equatable, Sendable {
    case bluetoothUnavailable
    case peripheralNotFound
    case connectionFailed(String)
    case disconnected
    case characteristicNotFound(GATTUUID)
    case operationFailed(String)
}
