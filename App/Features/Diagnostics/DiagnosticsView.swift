import BandBluetooth
import BandCore
import BandSync
import SwiftUI

/// Ferramentas para entender o que a pulseira oferece e o que ela realmente respondeu.
struct DiagnosticsView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source
    @State private var isConnecting = false

    var body: some View {
        Page {
            if source.isDemo { SimulatedNotice() }
            guidedTestCard
            connectionCard
            if let report = band.compatibility { CompatibilityCard(report: report) }
            links
            safetyCard
        }
        .navigationTitle("Diagnóstico Bluetooth")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isConnecting) { ConnectView() }
    }

    private var guidedTestCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Teste guiado").font(Typography.section)
                Text(
                    "Pergunta à pulseira tudo o que o app sabe pedir e anota o que ela respondeu. É a prova de compatibilidade: leva cerca de 2 minutos e gera um relatório para compartilhar."
                )
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
                NavigationLink("Abrir teste guiado") { GuidedTestView() }
                    .buttonStyle(.primaryAction)
                    .accessibilityIdentifier("abrir-teste")
            }
        }
    }

    private var connectionCard: some View {
        let presentation = BandPresentation(band.status, clock: source.clock)
        return Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Conexão").font(Typography.section)
                VStack(alignment: .leading, spacing: 3) {
                    StatusLabel(
                        text: presentation.title, symbol: presentation.symbol, tone: presentation.tone,
                        isWorking: presentation.isWorking)
                    Text(presentation.detail).font(.footnote).foregroundStyle(Palette.secondaryText)
                }
                if let identity = band.identity {
                    Divided()
                    InfoRow(label: "Nome", value: identity.advertisedName ?? "Não informado")
                    InfoRow(label: "Fabricante", value: identity.manufacturer ?? "Não informado")
                    InfoRow(label: "Hardware", value: identity.hardwareRevision ?? "Não informado")
                    InfoRow(label: "Firmware", value: identity.firmwareRevision ?? "Não informado")
                    InfoRow(label: "Software", value: identity.softwareRevision ?? "Não informado")
                }
                Button(band.session == nil ? "Buscar e conectar" : "Trocar de aparelho") { isConnecting = true }
                    .buttonStyle(.secondaryAction)
            }
        }
    }

    private var links: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                NavigationLink {
                    GATTView()
                } label: {
                    LinkRow(
                        title: "Serviços e características", symbol: "list.bullet.indent",
                        detail: band.snapshot.map { "\($0.services.count)" })
                }
                .accessibilityIdentifier("servicos")
                Divided().padding(.leading, 52)
                NavigationLink {
                    LogView()
                } label: {
                    LinkRow(title: "Registro da comunicação", symbol: "text.alignleft")
                }
                .accessibilityIdentifier("registro")
            }
        }
        .buttonStyle(.plain)
    }

    private var safetyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Label("O que este app nunca envia", systemImage: "hand.raised.fill")
                    .font(.subheadline.weight(.semibold))
                Text(
                    "Restaurar de fábrica, reiniciar, atualizar firmware, transferir arquivos e comandos sem função conhecida. Eles não existem no código, e uma segunda verificação barra qualquer comando fora da lista permitida antes de cada envio."
                )
                .font(.footnote)
                .foregroundStyle(Palette.secondaryText)
            }
        }
    }
}

/// Lembrete dentro das telas técnicas da demonstração.
struct SimulatedNotice: View {
    var body: some View {
        StatusLabel(
            text: "Pulseira simulada. Nada aqui prova compatibilidade com a pulseira real.",
            symbol: "theatermasks.fill", tone: .caution)
    }
}

/// Árvore GATT encontrada na última conexão.
struct GATTView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source

    var body: some View {
        Page {
            if source.isDemo { SimulatedNotice() }
            if let snapshot = band.snapshot, !snapshot.services.isEmpty {
                ForEach(snapshot.services) { service in
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.medium) {
                            identifier(service.uuid, isService: true)
                            ForEach(service.characteristics) { characteristic in
                                Divided()
                                VStack(alignment: .leading, spacing: 4) {
                                    identifier(characteristic.uuid, isService: false)
                                    Text(characteristic.properties.labels.joined(separator: " · "))
                                        .font(.caption)
                                        .foregroundStyle(Palette.secondaryText)
                                }
                            }
                        }
                    }
                }
            } else {
                EmptyMessage(
                    symbol: "list.bullet.indent", title: "Nada examinado ainda",
                    detail: "Conecte um aparelho para ver os serviços que ele oferece.")
            }
        }
        .navigationTitle("Serviços")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func identifier(_ uuid: GATTUUID, isService: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(uuid.knownName ?? (isService ? "Serviço sem nome conhecido" : "Uso desconhecido"))
                .font(isService ? .body.weight(.semibold) : .subheadline)
            Text(uuid.text)
                .font(.caption.monospaced())
                .foregroundStyle(Palette.secondaryText)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
