import BandAnalytics
import BandCore
import SwiftUI

// MARK: - Cartões

struct Card<Content: View>: View {
    var padding: CGFloat = Spacing.page
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Palette.hairline, lineWidth: 1)
            }
    }
}

/// Título de cartão: símbolo na cor da métrica, texto na cor do texto.
struct CardHeader: View {
    let style: MetricStyle
    var title: String?
    var showsDisclosure = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: style.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(style.color)
                .frame(minWidth: 18)
                .accessibilityHidden(true)
            Text(title ?? style.title)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if showsDisclosure {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Palette.tertiaryText)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Typography.section)
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Spacing.small)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Um número com a sua unidade. A unidade é menor e mais discreta.
struct Figure: View {
    let value: String
    var unit: String?
    var font: Font = Typography.figure

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(font)
                .foregroundStyle(Palette.text)
                .contentTransition(.numericText())
            if let unit {
                Text(unit)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// Par rótulo e valor para grades de resumo.
struct Fact: View {
    let label: String
    let value: String
    var unit: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
            Figure(value: value, unit: unit, font: Typography.smallFigure)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Pares lado a lado; com letras grandes, um embaixo do outro.
struct FactRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.medium))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.small))
        layout { content }
    }
}

/// Linha "rótulo … valor" das listas técnicas.
struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Palette.secondaryText)
            Spacer(minLength: Spacing.regular)
            Text(value)
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

struct Divided: View {
    var body: some View { Palette.hairline.frame(height: 1) }
}

/// Situação com símbolo e texto; a cor só reforça.
struct StatusLabel: View {
    enum Tone { case positive, caution, critical, neutral }
    let text: String
    let symbol: String
    let tone: Tone

    var body: some View {
        // Um Label dentro de uma lista ganha a largura de ícone da lista; aqui o símbolo fica junto.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tone.color).accessibilityHidden(true)
            Text(text).foregroundStyle(Palette.text)
        }
        .font(.footnote.weight(.medium))
        .accessibilityElement(children: .combine)
    }
}

extension StatusLabel.Tone {
    var color: Color {
        switch self {
        case .positive: Palette.positive
        case .caution: Palette.caution
        case .critical: Palette.critical
        case .neutral: Palette.secondaryText
        }
    }
}

/// Variação em relação ao período anterior: seta, sinal e texto. Sem julgar se é bom ou ruim.
struct ComparisonText: View {
    let comparison: PeriodComparison?
    let unavailable: String
    let describe: (PeriodComparison) -> String

    var body: some View {
        if let comparison {
            Label(describe(comparison), systemImage: comparison.symbol)
                .labelStyle(.titleAndIcon)
                .font(.footnote)
                .foregroundStyle(Palette.secondaryText)
        } else {
            Text(unavailable)
                .font(.footnote)
                .foregroundStyle(Palette.tertiaryText)
        }
    }
}

extension PeriodComparison {
    var symbol: String {
        switch direction {
        case .up: "arrow.up.right"
        case .down: "arrow.down.right"
        case .stable: "arrow.right"
        }
    }
}

// MARK: - Botões

struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .padding(.horizontal, Spacing.regular)
            .background(Palette.accent, in: .rect(cornerRadius: Radius.inner, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(.rect)
    }
}

struct SecondaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .padding(.horizontal, Spacing.regular)
            .background(Palette.raised, in: .rect(cornerRadius: Radius.inner, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(.rect)
    }
}

/// Cartão tocável: recua levemente sob o dedo.
struct CardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect(cornerRadius: Radius.card))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Motion.gentle, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryActionStyle {
    static var primaryAction: PrimaryActionStyle { PrimaryActionStyle() }
}

extension ButtonStyle where Self == SecondaryActionStyle {
    static var secondaryAction: SecondaryActionStyle { SecondaryActionStyle() }
}

extension ButtonStyle where Self == CardPressStyle {
    static var cardPress: CardPressStyle { CardPressStyle() }
}

// MARK: - Telas

/// Rolagem padrão das telas, com o fundo e as margens do app.
struct Page<Content: View>: View {
    var spacing: CGFloat = Spacing.regular
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .padding(.horizontal, Spacing.page)
                .padding(.top, Spacing.small)
                .padding(.bottom, Spacing.extraLarge)
        }
        .background {
            // Um brilho discreto da cor de destaque no alto da tela, que some antes do meio.
            ZStack {
                Palette.background
                LinearGradient(
                    colors: [Palette.accent.opacity(0.08), Palette.accent.opacity(0)],
                    startPoint: .top, endPoint: .center)
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// Mensagem para quando ainda não há o que mostrar, com o próximo passo.
struct EmptyMessage<Actions: View>: View {
    let symbol: String
    let title: String
    let detail: String
    @ViewBuilder var actions: Actions

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
                Text(title).font(Typography.section)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                actions
            }
        }
    }
}

extension EmptyMessage where Actions == EmptyView {
    init(symbol: String, title: String, detail: String) {
        self.init(symbol: symbol, title: title, detail: detail) { EmptyView() }
    }
}

/// Seletor de período, igual em todas as telas.
struct SegmentPicker<Value: Hashable & Identifiable>: View {
    let title: String
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(options) { option in Text(label(option)).tag(option) }
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Estado de carregamento de uma tela: mantém o conteúdo anterior enquanto busca o novo.
enum LoadState<Value> {
    case loading
    case loaded(Value)
    case failed

    var value: Value? {
        if case .loaded(let value) = self { value } else { nil }
    }
}

struct LoadFailure: View {
    let retry: () -> Void

    var body: some View {
        EmptyMessage(
            symbol: "exclamationmark.triangle", title: "Não foi possível ler os dados",
            detail: "O histórico continua guardado neste iPhone."
        ) {
            Button("Tentar de novo", action: retry).buttonStyle(.secondaryAction)
        }
    }
}
