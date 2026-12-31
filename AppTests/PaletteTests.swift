import SwiftUI
import Testing
import UIKit

@testable import BandApp

/// Contraste mínimo de 4,5:1 (WCAG AA) para todo texto, nos dois temas.
@MainActor
@Suite("Contraste das cores")
struct PaletteTests {
    private func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            .getRed(&red, green: &green, blue: &blue, alpha: nil)
        func linear(_ channel: CGFloat) -> Double {
            let value = Double(channel)
            return value <= 0.040_45 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    private func contrast(_ first: Color, _ second: Color, _ style: UIUserInterfaceStyle) -> Double {
        let a = luminance(first, style)
        let b = luminance(second, style)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    @Test("Textos sobre o fundo e os cartões", arguments: [UIUserInterfaceStyle.dark, .light])
    func text(style: UIUserInterfaceStyle) {
        for ink in [Palette.text, Palette.secondaryText, Palette.tertiaryText, Palette.accent] {
            #expect(contrast(ink, Palette.background, style) >= 4.5)
            #expect(contrast(ink, Palette.surface, style) >= 4.5)
        }
    }

    @Test("Texto do botão principal e dos botões secundários", arguments: [UIUserInterfaceStyle.dark, .light])
    func buttons(style: UIUserInterfaceStyle) {
        #expect(contrast(Palette.onAccent, Palette.accent, style) >= 4.5)
        #expect(contrast(Palette.text, Palette.raised, style) >= 4.5)
        #expect(contrast(Palette.text, Palette.demo, style) >= 4.5)
        #expect(contrast(Palette.secondaryText, Palette.demo, style) >= 4.5)
    }

    @Test("Marcas dos gráficos se destacam do cartão (3:1)", arguments: [UIUserInterfaceStyle.dark, .light])
    func marks(style: UIUserInterfaceStyle) {
        for metric in MetricStyle.allCases {
            #expect(contrast(metric.color, Palette.surface, style) >= 3, "\(metric.title)")
        }
        for tone in [Palette.positive, Palette.caution, Palette.critical] {
            #expect(contrast(tone, Palette.surface, style) >= 3)
        }
    }
}
