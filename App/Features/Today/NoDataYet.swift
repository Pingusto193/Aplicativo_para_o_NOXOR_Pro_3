import SwiftUI

/// Primeira tela de quem ainda não sincronizou nada.
struct NoDataYet: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source

    var body: some View {
        EmptyMessage(
            symbol: "sensor.tag.radiowaves.forward", title: "Nenhuma medição ainda",
            detail: source.band.rememberedBand == nil
                ? "Conecte a pulseira para trazer o sono, os batimentos e os passos que ela já guardou."
                : "A pulseira está escolhida. As medições aparecem aqui depois da primeira sincronização."
        ) {
            Button(source.band.rememberedBand == nil ? "Conectar pulseira" : "Ver situação da pulseira") {
                model.isConnecting = true
            }
            .buttonStyle(.primaryAction)
            .accessibilityIdentifier("conectar-pulseira")
            if !source.isDemo {
                Button {
                    Task { await model.startDemo(.typicalDay) }
                } label: {
                    BusyLabel(
                        title: "Explorar com dados demonstrativos", isBusy: model.isPreparingDemo,
                        color: Palette.accent)
                }
                .buttonStyle(.secondaryAction)
                .disabled(model.isPreparingDemo)
            }
        }
    }
}
