import SwiftUI
import UIKit

nonisolated enum Spacing {
    static let tiny: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let regular: CGFloat = 16
    static let large: CGFloat = 20
    static let extraLarge: CGFloat = 28
    /// Margem lateral das telas.
    static let page: CGFloat = 18
}

nonisolated enum Radius {
    static let card: CGFloat = 22
    static let inner: CGFloat = 14
}

/// Fonte do sistema em dois papéis: títulos na largura expandida, que dá ao app a sua voz de
/// instrumento, e todo o resto na largura normal. Tudo acompanha o tamanho de texto do iPhone.
enum Typography {
    static let display = Font.system(.title, weight: .semibold).width(.expanded)
    static let section = Font.system(.headline, weight: .semibold).width(.expanded)
    static let cardTitle = Font.system(.subheadline, weight: .medium)
    /// Número principal de um cartão.
    static let figure = Font.system(.title, weight: .semibold)
    static let smallFigure = Font.system(.title3, weight: .semibold)
    static let axis = Font.system(.caption2).monospacedDigit()

    static func applyToNavigationBars() {
        func font(_ style: UIFont.TextStyle, _ size: CGFloat) -> UIFont {
            UIFontMetrics(forTextStyle: style).scaledFont(
                for: .systemFont(ofSize: size, weight: .semibold, width: .expanded),
                maximumPointSize: size * 1.35)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: font(.largeTitle, 30)]
        bar.titleTextAttributes = [.font: font(.headline, 16)]
    }
}

nonisolated enum Motion {
    static let standard = Animation.spring(duration: 0.42, bounce: 0.12)
    static let gentle = Animation.easeInOut(duration: 0.25)
}
