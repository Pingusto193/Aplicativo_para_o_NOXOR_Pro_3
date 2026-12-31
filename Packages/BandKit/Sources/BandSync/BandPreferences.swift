import Foundation

/// Pulseira escolhida pela pessoa. O identificador é o que o iOS cria para este iPhone;
/// não é o endereço físico do aparelho.
public struct RememberedBand: Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String?
    /// Falso depois que a pessoa desconecta manualmente: o app não insiste em reconectar.
    public var reconnectsAutomatically: Bool

    public init(id: UUID, name: String?, reconnectsAutomatically: Bool = true) {
        self.id = id
        self.name = name
        self.reconnectsAutomatically = reconnectsAutomatically
    }
}

/// Preferências ligadas à pulseira. Nenhuma delas é dado de saúde.
@MainActor
public protocol BandPreferences: AnyObject {
    var rememberedBand: RememberedBand? { get set }
    /// Autorização para acertar o relógio da pulseira. `nil`: ainda não foi perguntado.
    var allowsClockAdjustment: Bool? { get set }
    /// Autorização para abrir sessão antes de ler sono e SpO₂. Só é oferecida se o teste guiado
    /// mostrar que esta pulseira não responde sem isso.
    var opensDetailedSession: Bool { get set }
}

@MainActor
public final class UserDefaultsBandPreferences: BandPreferences {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var rememberedBand: RememberedBand? {
        get {
            defaults.data(forKey: "band.remembered").flatMap {
                try? JSONDecoder().decode(RememberedBand.self, from: $0)
            }
        }
        set {
            defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "band.remembered")
        }
    }

    public var allowsClockAdjustment: Bool? {
        get { defaults.object(forKey: "band.clockAdjustment") as? Bool }
        set { defaults.set(newValue, forKey: "band.clockAdjustment") }
    }

    public var opensDetailedSession: Bool {
        get { defaults.bool(forKey: "band.detailedSession") }
        set { defaults.set(newValue, forKey: "band.detailedSession") }
    }
}

@MainActor
public final class InMemoryBandPreferences: BandPreferences {
    public var rememberedBand: RememberedBand?
    public var allowsClockAdjustment: Bool?
    public var opensDetailedSession = false

    public init(rememberedBand: RememberedBand? = nil, allowsClockAdjustment: Bool? = nil) {
        self.rememberedBand = rememberedBand
        self.allowsClockAdjustment = allowsClockAdjustment
    }
}
