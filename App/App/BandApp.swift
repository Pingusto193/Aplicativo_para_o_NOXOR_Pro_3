import SwiftUI
import UIKit

@main
struct BandApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            RootView(showsOpening: delegate.model.showsOpening)
                .environment(delegate.model)
                .environment(delegate.model.settings)
        }
    }
}

/// O delegado existe por um motivo: quando a pulseira envia algo com o app fechado, o iOS relança o
/// app em segundo plano e o rádio precisa ser recriado antes de qualquer tela aparecer.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let model = AppModel(options: .current)

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Typography.applyToNavigationBars()
        model.start()
        return true
    }
}
