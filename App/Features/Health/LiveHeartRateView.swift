import BandBluetooth
import BandSync
import SwiftUI

/// Medição da frequência cardíaca em tempo real, direto da pulseira.
struct LiveHeartRateView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source
    @Environment(\.dismiss) private var dismiss

    private var isConnected: Bool { band.session != nil }

    /// Ritmo das batidas na tela. Fora do pulso, o último valor continua escrito, mas nada bate.
    private var measuredRate: Int? {
        band.live?.phase == .measuring ? band.live?.value : nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.large) {
                if source.isDemo {
                    StatusLabel(text: "Valores simulados", symbol: "theatermasks.fill", tone: .caution)
                }
                // Os espaços cedem primeiro e o coração depois: em telas pequenas ele encolhe e nada sai da tela.
                Spacer(minLength: 0).layoutPriority(-1)
                BeatingHeart(isActive: band.live?.isActive == true) { measuredRate }
                reading
                LiveTrail(values: band.live?.trail ?? []).frame(height: 64)
                Spacer(minLength: 0).layoutPriority(-1)
                message
                action
            }
            .frame(maxWidth: .infinity)
            .padding(Spacing.large)
            .background(Palette.background)
            .animation(Motion.standard, value: band.live?.phase)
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

    private var reading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(band.live?.value.map(String.init) ?? "–")
                .font(.system(size: 84, weight: .semibold))
                .contentTransition(.numericText())
                .animation(Motion.standard, value: band.live?.value)
            Text("bpm").font(.title3).foregroundStyle(Palette.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("fc-ao-vivo")
    }

    private var message: some View {
        Text(messageText)
            .font(.subheadline)
            .foregroundStyle(Palette.secondaryText)
            .multilineTextAlignment(.center)
            .contentTransition(.opacity)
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
