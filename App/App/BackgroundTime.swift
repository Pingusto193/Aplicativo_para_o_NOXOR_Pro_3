import UIKit

/// Pede ao iOS alguns segundos a mais, para terminar uma leitura quando a pessoa sai do app no meio dela.
final class BackgroundTime {
    private var task = UIBackgroundTaskIdentifier.invalid

    /// Devolve a ação que encerra o pedido. O iOS fecha o app que não encerra.
    static func request() -> @MainActor () -> Void {
        let time = BackgroundTime()
        time.task = UIApplication.shared.beginBackgroundTask(withName: "Leitura da pulseira") { time.end() }
        return { time.end() }
    }

    private func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
