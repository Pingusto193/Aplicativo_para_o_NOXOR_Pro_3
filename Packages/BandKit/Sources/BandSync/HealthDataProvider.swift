import BandBluetooth
import BandCore
import BandPersistence
import Foundation

/// O que a tela precisa saber sobre a pulseira, venha ela do Bluetooth ou da demonstração.
public struct BandStatus: Hashable, Sendable {
    public var state: BandConnectionState
    public var name: String?
    public var battery: BatteryReading?
    public var lastSync: Date?
    public var hardwareRevision: String?
    public var firmwareRevision: String?

    public init(
        state: BandConnectionState, name: String? = nil, battery: BatteryReading? = nil,
        lastSync: Date? = nil, hardwareRevision: String? = nil, firmwareRevision: String? = nil
    ) {
        self.state = state
        self.name = name
        self.battery = battery
        self.lastSync = lastSync
        self.hardwareRevision = hardwareRevision
        self.firmwareRevision = firmwareRevision
    }
}

/// Fonte de dados do aplicativo. As telas só conhecem este contrato.
///
/// Implementações: `BluetoothDataProvider` (dados reais) e `MockDataProvider` (demonstração).
/// Uma futura fonte do app Saúde entraria aqui, com autorização própria, sem mudar as telas.
@MainActor
public protocol HealthDataProvider: AnyObject {
    /// Verdadeiro quando tudo o que esta fonte entrega é fictício.
    var isDemo: Bool { get }
    /// Banco exclusivo desta fonte. O da demonstração fica só na memória.
    var store: HealthStore { get }
    var clock: BandClock { get }
    var status: BandStatus { get }
    /// Muda quando há dados novos; as telas recarregam ao perceber.
    var dataRevision: Int { get }
    func refresh() async
}
