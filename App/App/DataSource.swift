import BandBluetooth
import BandDashboard
import BandDemo
import BandSync
import Foundation
import Observation

/// A fonte que as telas estão mostrando agora: real ou demonstração, nunca as duas.
@Observable
final class DataSource: Identifiable {
    let id = UUID()
    let provider: any HealthDataProvider
    /// Controlador da pulseira desta fonte. Na demonstração, ligado a uma pulseira simulada.
    let band: BandController
    let scenario: DemoScenario?

    init(_ provider: BluetoothDataProvider) {
        self.provider = provider
        band = provider.controller
        scenario = nil
    }

    init(_ provider: MockDataProvider) {
        self.provider = provider
        band = provider.controller
        scenario = provider.scenario
    }

    var isDemo: Bool { provider.isDemo }
    var clock: BandClock { provider.clock }
    var builder: DashboardBuilder { DashboardBuilder(store: provider.store) }
}
