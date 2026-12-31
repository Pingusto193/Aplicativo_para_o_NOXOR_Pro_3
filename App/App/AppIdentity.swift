import Foundation

/// Nome e versão do app, sempre lidos do Info.plist.
/// Para renomear o aplicativo, altere `APP_DISPLAY_NAME` em Config/App.xcconfig.
enum AppIdentity {
    static var name: String {
        string("CFBundleDisplayName") ?? string("CFBundleName") ?? "App"
    }

    static var version: String { string("CFBundleShortVersionString") ?? "?" }
    static var build: String { string("CFBundleVersion") ?? "?" }
    static var bundleIdentifier: String { Bundle.main.bundleIdentifier ?? "app" }

    private static func string(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, !value.isEmpty
        else { return nil }
        return value
    }
}
