import BandDashboard
import BandDemo
import Foundation
import Observation
import SwiftUI

/// Preferências do app. Nenhuma medição de saúde é guardada aqui.
@Observable
final class AppSettings {
    enum Appearance: String, CaseIterable, Identifiable {
        case dark, light, system

        var id: String { rawValue }

        var title: String {
            switch self {
            case .dark: "Escuro"
            case .light: "Claro"
            case .system: "Igual ao iPhone"
            }
        }

        var colorScheme: ColorScheme? {
            switch self {
            case .dark: .dark
            case .light: .light
            case .system: nil
            }
        }
    }

    private enum Key {
        static let name = "profile.name"
        static let stepGoal = "goal.steps"
        static let sleepGoal = "goal.sleepMinutes"
        static let appearance = "appearance"
        static let unit = "distanceUnit"
        static let backup = "includesBackup"
        static let welcome = "hasSeenWelcome"
        static let scenario = "demoScenario"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var profileName: String { didSet { defaults.set(profileName, forKey: Key.name) } }
    var goals: Goals {
        didSet {
            defaults.set(goals.steps, forKey: Key.stepGoal)
            defaults.set(goals.sleepMinutes, forKey: Key.sleepGoal)
        }
    }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    var distanceUnit: DistanceUnit { didSet { defaults.set(distanceUnit.rawValue, forKey: Key.unit) } }
    /// Incluir as medições no backup do iPhone. Desligado por padrão: o backup sai do aparelho.
    var includesBackup: Bool { didSet { defaults.set(includesBackup, forKey: Key.backup) } }
    var hasSeenWelcome: Bool { didSet { defaults.set(hasSeenWelcome, forKey: Key.welcome) } }
    /// Preenchido enquanto o modo demonstração está ligado.
    var demoScenario: DemoScenario? { didSet { defaults.set(demoScenario?.rawValue, forKey: Key.scenario) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let standard = Goals()
        profileName = defaults.string(forKey: Key.name) ?? ""
        goals = Goals(
            steps: defaults.object(forKey: Key.stepGoal) as? Int ?? standard.steps,
            sleepMinutes: defaults.object(forKey: Key.sleepGoal) as? Int ?? standard.sleepMinutes)
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .dark
        distanceUnit =
            defaults.string(forKey: Key.unit).flatMap(DistanceUnit.init(rawValue:)) ?? .kilometers
        includesBackup = defaults.bool(forKey: Key.backup)
        hasSeenWelcome = defaults.bool(forKey: Key.welcome)
        demoScenario = defaults.string(forKey: Key.scenario).flatMap(DemoScenario.init(rawValue:))
    }
}
