import BandDemo
import SwiftUI

/// Primeira abertura: o que o app faz, a promessa de privacidade e dois caminhos.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isStageOpen) private var isStageOpen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Quanto do mostrador já foi desenhado.
    @State private var progress = 0.0
    @State private var hasEntered = false

    var body: some View {
        // Em tela pequena o desenho encolhe para as três garantias caberem; com letra grande, rola.
        ViewThatFits(in: .vertical) {
            content(markSize: 260)
            content(markSize: 150)
            ScrollView { content(markSize: 150) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom) { actions }
        .background(Palette.background)
        // Os itens entram em fila, como dentro de um cartão.
        .environment(\.isRevealed, hasEntered)
        .task(id: isStageOpen) { enter() }
    }

    private func enter() {
        guard isStageOpen, !hasEntered else { return }
        withAnimation(Motion.entrance) { hasEntered = true }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 1.6).delay(0.15)) { progress = 1 }
    }

    private func content(markSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.extraLarge) {
            DayMark(progress: progress)
                .frame(width: markSize, height: markSize)
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.large)
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Seu dia inteiro,\nem 24 horas")
                    .font(.system(.largeTitle, weight: .semibold).width(.expanded))
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(
                    "O \(AppIdentity.name) lê a sua pulseira direto por Bluetooth e guarda sono, batimentos e passos só neste iPhone."
                )
                .font(.body)
                .foregroundStyle(Palette.secondaryText)
            }
            .cascade(2)
            VStack(alignment: .leading, spacing: Spacing.medium) {
                point("lock.fill", "Sem conta, sem servidor e sem internet").cascade(4)
                point("sensor.tag.radiowaves.forward.fill", "Nada é apagado nem atualizado na pulseira").cascade(5)
                point("stethoscope", "Um teste guiado mostra o que a sua pulseira realmente responde").cascade(6)
            }
        }
        .padding(.horizontal, Spacing.extraLarge)
        .padding(.bottom, Spacing.large)
    }

    private var actions: some View {
        VStack(spacing: Spacing.small) {
            Button("Começar com a minha pulseira") { withAnimation { model.finishWelcome() } }
                .buttonStyle(.primaryAction)
                .accessibilityIdentifier("comecar")
            Button {
                Task {
                    model.settings.hasSeenWelcome = true
                    await model.startDemo(.typicalDay)
                }
            } label: {
                BusyLabel(
                    title: model.isPreparingDemo ? "Preparando…" : "Explorar com dados demonstrativos",
                    isBusy: model.isPreparingDemo, color: Palette.accent)
            }
            .buttonStyle(.secondaryAction)
            .disabled(model.isPreparingDemo)
            .accessibilityIdentifier("explorar")
        }
        .cascade(8)
        .padding(.horizontal, Spacing.extraLarge)
        .padding(.vertical, Spacing.medium)
        .background(Palette.background)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
            Image(systemName: symbol)
                .bouncesOnReveal()
                .foregroundStyle(Palette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}
