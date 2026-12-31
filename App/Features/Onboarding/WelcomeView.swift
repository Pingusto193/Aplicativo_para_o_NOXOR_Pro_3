import BandDemo
import SwiftUI

/// Primeira abertura: o que o app faz, a promessa de privacidade e dois caminhos.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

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
    }

    private func content(markSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.extraLarge) {
            WelcomeMark()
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
            VStack(alignment: .leading, spacing: Spacing.medium) {
                point("lock.fill", "Sem conta, sem servidor e sem internet")
                point("sensor.tag.radiowaves.forward.fill", "Nada é apagado nem atualizado na pulseira")
                point("stethoscope", "Um teste guiado mostra o que a sua pulseira realmente responde")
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
            Button(model.isPreparingDemo ? "Preparando…" : "Explorar com dados demonstrativos") {
                Task {
                    model.settings.hasSeenWelcome = true
                    await model.startDemo(.typicalDay)
                }
            }
            .buttonStyle(.secondaryAction)
            .disabled(model.isPreparingDemo)
            .accessibilityIdentifier("explorar")
        }
        .padding(.horizontal, Spacing.extraLarge)
        .padding(.vertical, Spacing.medium)
        .background(Palette.background)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
            Image(systemName: symbol)
                .foregroundStyle(Palette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}

/// O mostrador como desenho, sem número nem medida: não representa dado algum.
private struct WelcomeMark: View {
    @State private var reveal = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let bars: [(hour: Int, height: CGFloat)] = [
        (7, 0.35), (8, 0.8), (9, 0.45), (10, 0.3), (12, 0.65), (13, 0.4), (15, 0.3), (17, 0.55), (18, 1),
        (19, 0.6), (20, 0.3),
    ]

    var body: some View {
        GeometryReader { proxy in
            let dial = DialGeometry(side: min(proxy.size.width, proxy.size.height))
            ZStack {
                Canvas { context, _ in
                    context.stroke(
                        dial.arc(from: 0, to: 1_440, radius: dial.sleepRadius), with: .color(Palette.raised),
                        lineWidth: DialGeometry.sleepWidth)
                    for hour in 0..<24 {
                        let base = dial.point(Double(hour * 60 + 30), radius: dial.stepsBase)
                        context.fill(
                            Path(ellipseIn: CGRect(x: base.x - 1.2, y: base.y - 1.2, width: 2.4, height: 2.4)),
                            with: .color(Palette.tertiaryText.opacity(0.6)))
                    }
                }
                Canvas { context, _ in
                    context.stroke(
                        dial.arc(from: 20, to: 420, radius: dial.sleepRadius), with: .color(Palette.sleep),
                        style: StrokeStyle(lineWidth: DialGeometry.sleepWidth, lineCap: .round))
                    for bar in Self.bars {
                        let minute = Double(bar.hour * 60 + 30)
                        var path = Path()
                        path.move(to: dial.point(minute, radius: dial.stepsBase))
                        path.addLine(
                            to: dial.point(
                                minute,
                                radius: dial.stepsBase + (dial.stepsTop - dial.stepsBase) * bar.height))
                        context.stroke(
                            path, with: .color(Palette.activity),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    }
                    var line = Path()
                    line.addLines(
                        stride(from: 0, through: 1_260, by: 15).map { minute in
                            // Ondulação decorativa entre os dois raios da faixa cardíaca.
                            let phase = Double(minute) / 1_440 * 2 * Double.pi
                            let wave = 0.45 - 0.35 * cos(phase) + 0.14 * sin(phase * 7)
                            let span = dial.heartOuter - dial.heartInner
                            return dial.point(Double(minute), radius: dial.heartInner + span * CGFloat(wave))
                        })
                    context.stroke(
                        line, with: .color(Palette.heart),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .mask {
                    Circle()
                        .trim(from: 0, to: reveal)
                        .stroke(style: StrokeStyle(lineWidth: dial.radius, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                        .padding(dial.radius / 2)
                }
            }
            .frame(width: dial.side, height: dial.side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion {
                reveal = 1
            } else {
                withAnimation(.easeOut(duration: 1.6).delay(0.2)) { reveal = 1 }
            }
        }
    }
}
