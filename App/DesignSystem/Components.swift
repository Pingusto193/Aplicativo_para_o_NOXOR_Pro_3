import BandAnalytics
import BandCore
import SwiftUI

// MARK: - Cartões

/// Entra na tela com um movimento curto e, a partir daí, os gráficos e números de dentro se desenham.
struct Card<Content: View>: View {
    var padding: CGFloat = Spacing.page
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .cardSurface()
            .reveal()
    }
}

extension View {
    /// Fundo, borda e largura de um cartão, sem a entrada animada.
    func cardSurface() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Palette.hairline, lineWidth: 1)
            }
    }

    /// O símbolo dá um pulo quando o bloco em volta entra na tela.
    func bouncesOnReveal() -> some View { modifier(BounceOnReveal()) }

    /// O símbolo se mexe enquanto algo está em andamento.
    func worksWhile(_ isWorking: Bool) -> some View { modifier(WorkingSymbol(isWorking: isWorking)) }
}

/// Nos símbolos de rádio as ondas correm; nos outros, o símbolo pulsa.
private struct WorkingSymbol: ViewModifier {
    let isWorking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isWorking)
            .symbolEffect(.pulse, options: .repeating, isActive: isWorking && !reduceMotion)
    }
}

private struct BounceOnReveal: ViewModifier {
    @State private var count = 0
    @Environment(\.isRevealed) private var isRevealed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .symbolEffect(.bounce, value: count)
            .onChange(of: isRevealed) { if isRevealed, !reduceMotion { count += 1 } }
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
                .bouncesOnReveal()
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
            .reveal()
    }
}

/// Um número com a sua unidade. A unidade é menor e mais discreta.
struct Figure: View {
    let value: String
    var unit: String?
    var font: Font = Typography.figure

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            RollingText(value)
                .font(font)
                .foregroundStyle(Palette.text)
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
            RollingText(value)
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
    /// Algo está em andamento agora.
    var isWorking = false

    var body: some View {
        // Um Label dentro de uma lista ganha a largura de ícone da lista; aqui o símbolo fica junto.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .worksWhile(isWorking)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            Text(text).foregroundStyle(Palette.text).contentTransition(.opacity)
        }
        .font(.footnote.weight(.medium))
        .animation(Motion.gentle, value: symbol)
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

/// O controle encolhe sob o dedo e volta com uma mola.
private struct PressFeedback: ViewModifier {
    let isPressed: Bool
    var scale: CGFloat = 0.96
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? scale : 1)
            .animation(Motion.press, value: isPressed)
    }
}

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
            .modifier(PressFeedback(isPressed: configuration.isPressed))
            .animation(Motion.gentle, value: isEnabled)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: configuration.isPressed) { _, isPressed in
                isPressed
            }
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
            .modifier(PressFeedback(isPressed: configuration.isPressed))
            .animation(Motion.gentle, value: isEnabled)
    }
}

/// Cartão tocável: recua sob o dedo.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect(cornerRadius: Radius.card))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .modifier(PressFeedback(isPressed: configuration.isPressed, scale: 0.965))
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

    @State private var queue = RevealQueue()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .padding(.horizontal, Spacing.page)
                .padding(.top, Spacing.small)
                .padding(.bottom, Spacing.extraLarge)
        }
        .environment(\.revealQueue, queue)
        .pageBackground()
        .scrollIndicators(.hidden)
    }
}

extension View {
    /// Fundo das telas, com o brilho do alto. As telas em lista usam o mesmo.
    func pageBackground() -> some View {
        background {
            ZStack {
                Palette.background
                PageGlow()
            }
            // Sem isto o fundo para na borda da rolagem, e a área do título e a das abas ficam em outra cor.
            .ignoresSafeArea()
        }
    }
}

/// Um brilho discreto da cor de destaque no alto da tela, que some antes do meio. Acende devagar quando a
/// tela abre.
private struct PageGlow: View {
    @State private var isLit = false

    var body: some View {
        LinearGradient(
            colors: [Palette.accent.opacity(0.08), Palette.accent.opacity(0)],
            startPoint: .top, endPoint: .center
        )
        .opacity(isLit ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 1.2)) { isLit = true } }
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
                EmptySymbol(name: symbol)
                Text(title).font(Typography.section).cascade(1)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .cascade(2)
                actions
            }
        }
    }
}

/// Símbolo das mensagens: pula ao aparecer e solta duas ondas, que param.
private struct EmptySymbol: View {
    let name: String
    @Environment(\.isRevealed) private var isRevealed

    var body: some View {
        Image(systemName: name)
            .bouncesOnReveal()
            .font(.title2)
            .foregroundStyle(Palette.secondaryText)
            .frame(width: 34, height: 34)
            .background { Ripple(isActive: isRevealed, color: Palette.tertiaryText) }
            .padding(.leading, -4)
            .accessibilityHidden(true)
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
