import SwiftUI
import UIKit

/// Todas as cores do app. Nenhuma tela define cor própria.
///
/// As cores das métricas foram escolhidas por cálculo, não no olho: contraste mínimo de 3:1 com o
/// cartão e separação para daltonismo entre as que aparecem juntas (docs/DESIGN_SYSTEM.md).
/// Texto nunca usa cor de métrica; quem identifica é o símbolo ou a marca ao lado.
nonisolated enum Palette {
    // MARK: Superfícies
    static let background = dynamic(light: 0xF3F1EC, dark: 0x0C0D0E)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x17191B)
    /// Trilhos, campos e botões secundários dentro de um cartão.
    static let raised = dynamic(light: 0xECEAE4, dark: 0x24282B)
    static let hairline = dynamic(light: 0x16181A, dark: 0xF3F1EC, opacity: 0.09)
    /// Faixa do modo demonstração.
    static let demo = dynamic(light: 0xE4D9C2, dark: 0x3A2F1C)

    // MARK: Textos
    static let text = dynamic(light: 0x16181A, dark: 0xF3F1EC)
    static let secondaryText = dynamic(light: 0x5B5C59, dark: 0xA8A69F)
    static let tertiaryText = dynamic(light: 0x686964, dark: 0x8B8A83)

    // MARK: Ação
    static let accent = dynamic(light: 0x1F6B5C, dark: 0x8FD6C2)
    static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x0C1512)

    // MARK: Métricas
    static let sleep = dynamic(light: 0x5167C4, dark: 0x9292F1)
    static let heart = dynamic(light: 0xC4312A, dark: 0xDF576C)
    static let variability = dynamic(light: 0x04785C, dark: 0x2CB4A3)
    static let activity = dynamic(light: 0xC78328, dark: 0xCB9142)
    static let stress = dynamic(light: 0x7F398A, dark: 0xA562B0)
    static let oxygen = dynamic(light: 0x3691BA, dark: 0x43AAD9)

    // MARK: Estágios do sono (uma cor, do mais leve ao mais profundo)
    static let stageRem = dynamic(light: 0x9AA6E7, dark: 0xBCBFF4)
    static let stageLight = dynamic(light: 0x5E69CB, dark: 0x8A8FE4)
    static let stageDeep = dynamic(light: 0x303482, dark: 0x5B5BC8)
    static let stageAwake = dynamic(light: 0x8D8676, dark: 0xBDB6A6)

    // MARK: Situação (sempre com símbolo e texto)
    static let positive = dynamic(light: 0x1B7F4D, dark: 0x5CC48F)
    static let caution = dynamic(light: 0x9A5B00, dark: 0xE5A13A)
    static let critical = dynamic(light: 0xB3261E, dark: 0xEF6A5F)

    static func dynamic(light: UInt32, dark: UInt32, opacity: CGFloat = 1) -> Color {
        // `@Sendable`: o iOS pode resolver cores fora da thread principal.
        Color(
            uiColor: UIColor { @Sendable traits in
                let hex = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: opacity)
            })
    }
}
