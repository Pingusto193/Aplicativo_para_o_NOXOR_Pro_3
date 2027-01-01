import BandBluetooth
import BandCore
import BandDashboard
import BandPersistence
import BandSync
import SwiftUI

/// Tudo sobre a pulseira em uma tela: situação, ações, relógio, informações e histórico.
struct BandView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source

    @State private var isConnecting = false
    @State private var isForgetting = false
    @State private var showsLiveMeasurement = false
    @State private var isFinding = false

    private var hasBand: Bool { band.rememberedBand != nil }
    private var isConnected: Bool { band.session != nil }
    /// Conexão que não serve: caiu no meio do exame ou é de um aparelho que foi recusado.
    private var needsNewAttempt: Bool {
        switch band.state {
        case .communicationError, .incompatible: true
        default: false
        }
    }

    var body: some View {
        Page {
            statusCard
            if hasBand {
                actions
                clockCard
                if needsDetailedSession { detailedSessionCard }
                informationCard
            }
            if let report = band.compatibility { CompatibilityCard(report: report) }
            links
            if hasBand {
                Button("Esquecer pulseira", role: .destructive) { isForgetting = true }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(Palette.critical)
            }
        }
        .navigationTitle("Pulseira")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isConnecting) { ConnectView() }
        .sheet(isPresented: $showsLiveMeasurement) { LiveHeartRateView() }
        .confirmationDialog(
            "Esquecer esta pulseira?", isPresented: $isForgetting, titleVisibility: .visible
        ) {
            Button("Esquecer", role: .destructive) { band.forgetBand() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("O app deixa de se conectar a ela. O seu histórico continua guardado neste iPhone.")
        }
    }

    // MARK: Situação

    private var statusCard: some View {
        let status = band.status
        let presentation = BandPresentation(status, clock: source.clock)
        return Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(status.name ?? "Nenhuma pulseira")
                            .font(.title3.weight(.semibold))
                        StatusLabel(
                            text: presentation.title, symbol: presentation.symbol, tone: presentation.tone,
                            isWorking: presentation.isWorking)
                        Text(presentation.detail)
                            .font(.footnote)
                            .foregroundStyle(Palette.secondaryText)
                            .contentTransition(.opacity)
                    }
                    Spacer()
                    if let battery = status.battery { batteryView(battery) }
                }
                if let progress = presentation.progress {
                    ProgressLine(value: progress).transition(.opacity)
                }
                if !hasBand {
                    Button("Conectar pulseira") { isConnecting = true }
                        .buttonStyle(.primaryAction)
                        .accessibilityIdentifier("conectar-pulseira")
                }
            }
            .animation(Motion.standard, value: presentation.title)
        }
    }

    private func batteryView(_ battery: BatteryReading) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: battery.symbol)
                    .contentTransition(.symbolEffect(.replace))
                RollingText("\(battery.level)%").fontWeight(.semibold).monospacedDigit()
            }
            .font(.title3)
            Text(DateText.elapsed(since: battery.date, now: source.clock.now(), in: source.clock.timeZone()))
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Bateria")
    }

    // MARK: Ações

    private var actions: some View {
        VStack(spacing: Spacing.small) {
            if needsNewAttempt {
                Button("Tentar de novo") {
                    if case .incompatible = band.state { band.reconnect() } else { Task { await band.retry() } }
                }
                .buttonStyle(.primaryAction)
                Button("Desconectar") { band.disconnect() }
                    .buttonStyle(.secondaryAction)
            } else if isConnected {
                Button {
                    Task { await source.provider.refresh() }
                } label: {
                    BusyLabel(
                        title: band.state.isBusy ? "Sincronizando…" : "Sincronizar agora",
                        isBusy: band.state.isBusy)
                }
                .buttonStyle(.primaryAction)
                .disabled(band.state.isBusy)
                .accessibilityIdentifier("sincronizar")
                HStack(spacing: Spacing.small) {
                    Button("Medir FC") { showsLiveMeasurement = true }
                        .buttonStyle(.secondaryAction)
                    Button {
                        isFinding = true
                        Task {
                            await band.findBand()
                            try? await Task.sleep(for: .seconds(2))
                            isFinding = false
                        }
                    } label: {
                        HStack(spacing: Spacing.small) {
                            if isFinding {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .worksWhile(true)
                                    .accessibilityHidden(true)
                                    .transition(.scale.combined(with: .opacity))
                            }
                            Text(isFinding ? "Vibrando…" : "Encontrar").contentTransition(.opacity)
                        }
                        .animation(Motion.standard, value: isFinding)
                    }
                    .buttonStyle(.secondaryAction)
                    .disabled(isFinding)
                }
                Button("Desconectar") { band.disconnect() }
                    .buttonStyle(.secondaryAction)
            } else if band.rememberedBand?.reconnectsAutomatically == true {
                Button("Buscar pulseira") { isConnecting = true }
                    .buttonStyle(.secondaryAction)
            } else {
                Button("Conectar de novo") { band.reconnect() }
                    .buttonStyle(.primaryAction)
            }
        }
        .reveal()
    }

    // MARK: Autorizações

    private var clockCard: some View {
        Card {
            Toggle(
                isOn: Binding(
                    get: { band.allowsClockAdjustment ?? false }, set: { band.setClockAdjustmentAllowed($0) })
            ) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Acertar o relógio da pulseira")
                    Text("A cada conexão, com a hora deste iPhone. Garante o horário certo das medições.")
                        .font(.footnote)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            .tint(Palette.accent)
        }
    }

    /// Só aparece quando o canal existe, mas a pulseira não respondeu nele.
    private var needsDetailedSession: Bool {
        band.opensDetailedSession
            || (band.compatibility?.result(.bulkChannel) == .passed
                && band.compatibility?.result(.detailedHistory) == .failed)
    }

    private var detailedSessionCard: some View {
        Card {
            Toggle(
                isOn: Binding(
                    get: { band.opensDetailedSession }, set: { band.setDetailedSessionAllowed($0) })
            ) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Abrir sessão para ler sono e SpO₂")
                    Text(
                        "Esta pulseira não respondeu sem isso. O app se apresenta com um nome neutro, como o QWatch Pro faz com a sua conta."
                    )
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                }
            }
            .tint(Palette.accent)
        }
    }

    // MARK: Informações

    private var informationCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Informações").font(Typography.section)
                InfoRow(label: "Nome anunciado", value: band.identity?.advertisedName ?? "Não informado")
                if let id = band.rememberedBand?.id {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Identificador").font(.subheadline).foregroundStyle(Palette.secondaryText)
                        Text(id.uuidString)
                            .font(.caption.monospaced())
                            .foregroundStyle(Palette.text)
                            .textSelection(.enabled)
                    }
                    .accessibilityElement(children: .combine)
                }
                InfoRow(label: "Hardware", value: band.identity?.hardwareRevision ?? "Não informado")
                InfoRow(label: "Firmware", value: band.identity?.firmwareRevision ?? "Não informado")
                InfoRow(
                    label: "Última sincronização",
                    value: band.lastSync.map {
                        DateText.elapsed(since: $0, now: source.clock.now(), in: source.clock.timeZone())
                    } ?? "Nunca")
            }
        }
    }

    private var links: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                NavigationLink {
                    SyncHistoryView()
                } label: {
                    LinkRow(title: "Histórico de sincronizações", symbol: "clock.arrow.circlepath")
                }
                Divided().padding(.leading, 52)
                NavigationLink {
                    DiagnosticsView()
                } label: {
                    LinkRow(title: "Diagnóstico Bluetooth", symbol: "stethoscope")
                }
                .accessibilityIdentifier("diagnostico")
            }
        }
        .buttonStyle(.plain)
    }
}

/// Linha de navegação dentro de um cartão.
struct LinkRow: View {
    let title: String
    let symbol: String
    var detail: String?

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: symbol)
                .foregroundStyle(Palette.secondaryText)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Palette.text)
            Spacer()
            if let detail {
                Text(detail).font(.subheadline).foregroundStyle(Palette.secondaryText).lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Palette.tertiaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.page)
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

/// O que cada sincronização trouxe, por categoria.
struct SyncHistoryView: View {
    @Environment(DataSource.self) private var source
    @State private var runs: [SyncRun]?

    var body: some View {
        Page {
            if let runs {
                if runs.isEmpty {
                    EmptyMessage(
                        symbol: "clock.arrow.circlepath", title: "Nenhuma sincronização ainda",
                        detail: "Cada leitura da pulseira aparece aqui, com o que chegou e o que falhou.")
                }
                ForEach(runs) { RunCard(run: $0) }
            }
        }
        .navigationTitle("Sincronizações")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: source.provider.dataRevision) {
            runs = (try? await source.provider.store.syncRuns(limit: 30)) ?? []
        }
    }
}

private struct RunCard: View {
    @Environment(DataSource.self) private var source
    let run: SyncRun

    private var outcome: (text: String, symbol: String, tone: StatusLabel.Tone) {
        switch run.outcome {
        case .succeeded: ("Completa", "checkmark.circle.fill", .positive)
        case .partial: ("Parcial", "exclamationmark.circle.fill", .caution)
        case .failed: ("Falhou", "xmark.circle.fill", .critical)
        case .cancelled: ("Interrompida", "minus.circle.fill", .neutral)
        case .running: ("Em andamento", "arrow.triangle.2.circlepath", .neutral)
        }
    }

    private var trigger: String {
        switch run.trigger {
        case .manual: "Pedida por você"
        case .automatic: "Automática"
        case .background: "Em segundo plano"
        }
    }

    var body: some View {
        let zone = source.clock.timeZone()
        let day = LocalDay(run.startedAt, in: zone)
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(DateText.relative(day, today: source.clock.today)), \(DateText.clock(run.startedAt, in: zone))")
                            .font(.body.weight(.semibold))
                        Text(trigger).font(.caption).foregroundStyle(Palette.secondaryText)
                    }
                    Spacer()
                    StatusLabel(text: outcome.text, symbol: outcome.symbol, tone: outcome.tone)
                }
                if let message = run.message {
                    Text(message).font(.footnote).foregroundStyle(Palette.secondaryText)
                }
                ForEach(run.items) { item in
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.category.label).foregroundStyle(Palette.secondaryText)
                        Spacer()
                        Text(item.summary).multilineTextAlignment(.trailing)
                    }
                    .font(.footnote)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension SyncRun.Item {
    var summary: String {
        switch outcome {
        case .updated:
            switch records {
            case 0: "Nada novo"
            case 1: "1 registro novo"
            default: "\(NumberText.grouped(records)) registros novos"
            }
        case .partial: "\(NumberText.grouped(records)) registros, incompleto"
        case .empty: "Sem dados na pulseira"
        case .unsupported: "Não suportado"
        case .failed: message ?? "Falhou"
        case .skipped: "Não solicitado"
        }
    }
}
