import BandCore
import BandDashboard
import BandPersistence
import BandSync
import SwiftUI

struct PrivacyView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source

    @State private var statistics: StoreStatistics?
    @State private var isConfirming = false
    @State private var outcome: (text: String, tone: StatusLabel.Tone)?

    var body: some View {
        Page {
            promises
            storageCard
            if source.isDemo {
                Text("Você está na demonstração. Saia dela para gerenciar os seus dados reais.")
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
            } else {
                backupCard
                deletionCard
            }
        }
        .navigationTitle("Privacidade")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: source.provider.dataRevision) { await loadStatistics() }
    }

    private var promises: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                promise(
                    "iphone", "Tudo fica neste iPhone",
                    "O app não tem conta, servidor, anúncio nem rastreamento. Ele não acessa a internet.")
                    .cascade(0)
                promise(
                    "lock.fill", "Protegido pelo iOS",
                    "Com o código do iPhone ativado, o banco de dados é cifrado pelo sistema, e os arquivos exportados só abrem com o aparelho desbloqueado."
                )
                .cascade(1)
                promise(
                    "text.alignleft", "Registro técnico temporário",
                    "A conversa com a pulseira fica só na memória e some quando o app fecha.")
                    .cascade(2)
                promise(
                    "hand.tap.fill", "Você decide o que sai",
                    "Relatórios e exportações só são enviados quando você toca em compartilhar.")
                    .cascade(3)
            }
        }
    }

    private func promise(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            Image(systemName: symbol)
                .bouncesOnReveal()
                .foregroundStyle(Palette.accent)
                .frame(width: 24)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(Palette.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var storageCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text(source.isDemo ? "Dados demonstrativos" : "Guardado neste iPhone")
                    .font(Typography.section)
                if let statistics {
                    InfoRow(label: "Medições", value: NumberText.grouped(statistics.sampleCount))
                    InfoRow(label: "Registros de atividade", value: NumberText.grouped(statistics.activityCount))
                    InfoRow(label: "Noites", value: NumberText.grouped(statistics.nightCount))
                    InfoRow(label: "Sincronizações", value: NumberText.grouped(statistics.syncCount))
                    InfoRow(
                        label: "Desde", value: statistics.firstDay.map(DateText.shortWithYear) ?? "Nenhum dado")
                }
            }
        }
    }

    private var backupCard: some View {
        Card {
            Toggle(
                isOn: Binding(
                    get: { settings.includesBackup },
                    set: { included in Task { await model.setIncludedInBackup(included) } })
            ) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Incluir no backup do iPhone")
                    Text(
                        "Desligado, seus dados não vão para o iCloud, mas se perdem ao trocar de aparelho ou apagar o app. Você também pode guardar uma exportação."
                    )
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                }
            }
            .tint(Palette.accent)
        }
    }

    private var deletionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Apagar tudo").font(Typography.section)
                Text(
                    "Remove as medições e o histórico de sincronizações deste iPhone. Não apaga nada da pulseira nem do QWatch Pro."
                )
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
                if let outcome {
                    StatusLabel(
                        text: outcome.text,
                        symbol: outcome.tone == .positive ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                        tone: outcome.tone)
                }
                Button("Apagar meus dados", role: .destructive) { isConfirming = true }
                    .frame(minHeight: 44)
                    .foregroundStyle(Palette.critical)
                    .accessibilityIdentifier("apagar-dados")
            }
        }
        .confirmationDialog(
            "Apagar todos os dados deste iPhone?", isPresented: $isConfirming, titleVisibility: .visible
        ) {
            Button("Apagar tudo", role: .destructive) { Task { await delete() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(
                "Não dá para desfazer. A pulseira ainda guarda os últimos 7 dias, que voltam na próxima sincronização."
            )
        }
    }

    private func delete() async {
        let result: (text: String, tone: StatusLabel.Tone)
        do {
            try await model.deleteAllHealthData()
            result = ("Dados apagados", .positive)
        } catch {
            result = ("Não foi possível apagar. Tente de novo.", .caution)
        }
        withAnimation(Motion.standard) { outcome = result }
        await loadStatistics()
    }

    private func loadStatistics() async {
        let loaded = try? await source.provider.store.statistics()
        withAnimation(Motion.standard) { statistics = loaded }
    }
}
