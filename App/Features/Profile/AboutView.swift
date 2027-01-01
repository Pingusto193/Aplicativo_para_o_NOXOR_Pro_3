import SwiftUI

struct AboutView: View {
    private struct Credit: Identifiable {
        let name: String
        let detail: String
        let address: String
        var id: String { name }
    }

    private let credits = [
        Credit(
            name: "OpenHK50", detail: "Capturas reais usadas nos testes. Licença MIT.",
            address: "github.com/Adventnl/OpenHK50"),
        Credit(
            name: "h59-band-application", detail: "Capturas reais usadas nos testes. Licença MIT.",
            address: "github.com/krishnakrsingh/h59-band-application"),
        Credit(
            name: "qring", detail: "Documentação do protocolo. Licença MIT.",
            address: "github.com/qlam-ai/qring"),
        Credit(
            name: "colmi_r02_client", detail: "Documentação do protocolo. Licença MIT.",
            address: "github.com/tahnok/colmi_r02_client"),
        Credit(
            name: "OpenH59, bandinha, colmi-docs e Gadgetbridge",
            detail: "Fatos sobre o protocolo, sem reuso de código.", address: "Endereços no repositório"),
    ]

    var body: some View {
        Page {
            Card {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Drawing(animation: Motion.sweep) { DayMark(progress: $0) }
                        .frame(width: 150, height: 150)
                        .frame(maxWidth: .infinity)
                    Text(AppIdentity.name).font(Typography.display).cascade(1)
                    Text("Versão \(AppIdentity.version) (\(AppIdentity.build))")
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondaryText)
                        .cascade(2)
                    Text("Aplicativo pessoal para ler a sua pulseira diretamente, sem conta e sem servidor.")
                        .font(.subheadline)
                        .cascade(3)
                }
            }
            paragraph(
                "Não é um dispositivo médico",
                "Os valores são estimativas de uma pulseira de uso geral. Não servem para diagnosticar, tratar ou acompanhar doenças. Se algo preocupar você, procure um profissional de saúde."
            )
            paragraph(
                "Projeto independente",
                "Sem vínculo com a NOXOR, com o QWatch Pro ou com o fabricante da pulseira. As marcas pertencem aos seus donos e aparecem só para identificar a compatibilidade."
            )
            Card {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Text("Créditos").font(Typography.section)
                    Text("O protocolo foi entendido graças a estes projetos abertos. O código do app é próprio.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondaryText)
                    ForEach(credits) { credit in
                        Divided()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(credit.name).font(.subheadline.weight(.semibold))
                            Text(credit.detail).font(.footnote).foregroundStyle(Palette.secondaryText)
                            Text(credit.address)
                                .font(.caption.monospaced())
                                .foregroundStyle(Palette.tertiaryText)
                                .textSelection(.enabled)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .navigationTitle("Sobre")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func paragraph(_ title: String, _ text: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(title).font(Typography.section)
                Text(text).font(.subheadline).foregroundStyle(Palette.secondaryText)
            }
        }
    }
}
