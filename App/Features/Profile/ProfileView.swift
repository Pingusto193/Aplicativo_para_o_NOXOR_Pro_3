import BandAnalytics
import BandCore
import BandDashboard
import BandSync
import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source
    @State private var editsGoals = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            SettingsList {
                Section("Você") {
                    HStack {
                        Text("Nome")
                        TextField("Como prefere ser chamado", text: $settings.profileName)
                            .multilineTextAlignment(.trailing)
                            .textContentType(.givenName)
                            .submitLabel(.done)
                            .foregroundStyle(Palette.secondaryText)
                    }
                    .reveal(.slide)
                    Button {
                        editsGoals = true
                    } label: {
                        SettingsRow(
                            title: "Metas", symbol: "target",
                            detail:
                                "\(NumberText.grouped(settings.goals.steps)) passos · \(DurationText.minutes(Double(settings.goals.sleepMinutes)))"
                        )
                    }
                }
                Section("Pulseira") {
                    NavigationLink {
                        BandView()
                    } label: {
                        BandRow()
                    }
                    .accessibilityIdentifier("pulseira")
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        SettingsRow(title: "Diagnóstico Bluetooth", symbol: "stethoscope")
                    }
                    .accessibilityIdentifier("diagnostico-perfil")
                    NavigationLink {
                        QualityView()
                    } label: {
                        SettingsRow(title: "Qualidade das medições", symbol: "checkmark.seal")
                    }
                    .accessibilityIdentifier("qualidade")
                }
                Section("Aparência") {
                    Picker(selection: $settings.appearance) {
                        ForEach(AppSettings.Appearance.allCases) { Text($0.title).tag($0) }
                    } label: {
                        SettingsRow(title: "Tema", symbol: "circle.lefthalf.filled")
                    }
                    Picker(selection: $settings.distanceUnit) {
                        ForEach(DistanceUnit.allCases) { Text($0.title).tag($0) }
                    } label: {
                        SettingsRow(title: "Distância", symbol: "ruler")
                    }
                }
                Section("Seus dados") {
                    NavigationLink {
                        ExportView()
                    } label: {
                        SettingsRow(title: "Exportar", symbol: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("exportar")
                    NavigationLink {
                        PrivacyView()
                    } label: {
                        SettingsRow(title: "Privacidade e armazenamento", symbol: "lock")
                    }
                    .accessibilityIdentifier("privacidade")
                }
                Section {
                    NavigationLink {
                        DemoView()
                    } label: {
                        SettingsRow(
                            title: "Modo demonstração", symbol: "theatermasks", detail: source.scenario?.title)
                    }
                    .accessibilityIdentifier("demonstracao")
                    NavigationLink {
                        AboutView()
                    } label: {
                        SettingsRow(
                            title: "Sobre o \(AppIdentity.name)", symbol: "info.circle",
                            detail: AppIdentity.version)
                    }
                    .accessibilityIdentifier("sobre")
                }
            }
            .navigationTitle("Perfil")
        }
        .sheet(isPresented: $editsGoals) { GoalEditor() }
    }
}

/// Lista nativa de ajustes nas cores do app. As linhas entram em fila, de cima para baixo.
struct SettingsList<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var queue = RevealQueue()

    var body: some View {
        List { content.listRowBackground(Palette.surface) }
            .environment(\.revealQueue, queue)
            .scrollContentBackground(.hidden)
            .background(Palette.background)
    }
}

struct SettingsRow: View {
    let title: String
    let symbol: String
    var detail: String?

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: symbol)
                .bouncesOnReveal()
                .foregroundStyle(Palette.secondaryText)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Palette.text)
            if let detail {
                Spacer(minLength: Spacing.small)
                Text(detail)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .combine)
        .reveal(.slide)
    }
}

private struct BandRow: View {
    @Environment(DataSource.self) private var source

    var body: some View {
        let status = source.provider.status
        let presentation = BandPresentation(status, clock: source.clock)
        HStack(spacing: Spacing.medium) {
            Image(systemName: "applewatch.side.right")
                .bouncesOnReveal()
                .foregroundStyle(Palette.secondaryText)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.name ?? "Nenhuma pulseira").foregroundStyle(Palette.text)
                StatusLabel(
                    text: presentation.summary, symbol: presentation.symbol, tone: presentation.tone,
                    isWorking: presentation.isWorking)
            }
            Spacer(minLength: Spacing.small)
            if let battery = status.battery {
                RollingText("\(battery.level)%").monospacedDigit().foregroundStyle(Palette.secondaryText)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .reveal(.slide)
    }
}
