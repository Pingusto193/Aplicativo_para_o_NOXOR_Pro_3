import BandBluetooth
import BandSync
import SwiftUI

/// Medição da frequência cardíaca em tempo real, direto da pulseira.
struct LiveHeartRateView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isConnected: Bool { band.session != nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.large) {
                if source.isDemo {
                    StatusLabel(text: "Valores simulados", symbol: "theatermasks.fill", tone: .caution)
                }
                Spacer(minLength: 0)
                pulse
                reading
                trail
                Spacer(minLength: 0)
                message
                action
            }
            .frame(maxWidth: .infinity)
            .padding(Spacing.large)
            .background(Palette.background)
            .navigationTitle("Frequência cardíaca")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
        }
        .presentationDetents([.large])
        .onAppear { band.dismissLive() }
        .onDisappear { band.stopLiveHeartRate() }
    }

    private var isMeasuring: Bool { band.live?.phase == .measuring }

    private var pulse: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 54))
            .foregroundStyle(Palette.heart)
            .symbolEffect(.pulse, options: .repeating, isActive: isMeasuring && !reduceMotion)
            .accessibilityHidden(true)
    }

    private var reading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(band.live?.value.map(String.init) ?? "–")
                .font(.system(size: 84, weight: .semibold))
                .contentTransition(.numericText())
                .animation(Motion.gentle, value: band.live?.value)
            Text("bpm").font(.title3).foregroundStyle(Palette.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("fc-ao-vivo")
    }

    private var trail: some View {
        Canvas { context, size in
            let values = band.live?.trail ?? []
            guard values.count > 1, let low = values.min(), let high = values.max() else { return }
            let span = CGFloat(max(12, high - low))
            let base = CGFloat(low + high) / 2 - span / 2
            var line = Path()
            line.addLines(
                values.enumerated().map { index, value in
                    CGPoint(
                        x: size.width * CGFloat(index) / CGFloat(max(1, values.count - 1)),
                        y: 3 + (size.height - 6) * (1 - (CGFloat(value) - base) / span))
                })
            context.stroke(
                line, with: .color(Palette.heart),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 64)
        .accessibilityHidden(true)
    }

    private var message: some View {
        Text(messageText)
            .font(.subheadline)
            .foregroundStyle(Palette.secondaryText)
            .multilineTextAlignment(.center)
            .frame(minHeight: 44)
    }

    private var messageText: String {
        guard isConnected else { return "Conecte a pulseira em Perfil para medir agora." }
        return switch band.live?.phase {
        case nil: "Deixe a pulseira firme no pulso e o braço parado."
        case .searching: "Procurando o pulso. Leva alguns segundos."
        case .measuring: "Medindo. Para sozinho em 2 minutos."
        case .notWorn: "A pulseira diz que não está no pulso. Ajuste-a e aguarde."
        case .finished:
            band.live?.value == nil
                ? "Nenhum valor confiável. Ajuste a pulseira e tente de novo." : "Medição guardada no histórico."
        case .failed(let reason): reason
        }
    }

    @ViewBuilder private var action: some View {
        if band.live?.isActive == true {
            Button("Parar") { band.stopLiveHeartRate() }
                .buttonStyle(.secondaryAction)
                .accessibilityIdentifier("parar-medicao")
        } else {
            Button(band.live == nil ? "Medir agora" : "Medir de novo") {
                band.dismissLive()
                band.startLiveHeartRate()
            }
            .buttonStyle(.primaryAction)
            .disabled(!isConnected)
            .accessibilityIdentifier("iniciar-medicao")
        }
    }
}
