import BandBluetooth
import BandCore
import BandSync
import SwiftUI

/// Conexão guiada: preparar, buscar, identificar e sincronizar. Nenhum aparelho é aceito só pelo
/// nome; quem decide é o exame de serviços e respostas.
struct ConnectView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Page(spacing: Spacing.large) {
                if source.isDemo {
                    StatusLabel(
                        text: "Demonstração: os aparelhos abaixo são simulados", symbol: "theatermasks.fill",
                        tone: .caution)
                }
                content
            }
            .animation(Motion.standard, value: band.state)
            .navigationTitle("Conectar pulseira")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
        .onDisappear { if case .scanning = band.state { band.stopScan() } }
    }

    @ViewBuilder private var content: some View {
        switch band.state {
        case .permissionDenied:
            PermissionHelp()
        case .bluetoothUnavailable(let issue) where band.isActive:
            RadioHelp(issue: issue)
        case .connecting, .connected, .identifyingProtocol, .syncing, .syncCompleted:
            ConnectionProgress { dismiss() }
        case .incompatible(let reason):
            IncompatibleHelp(reason: reason)
        case .communicationError(let message):
            CommunicationHelp(message: message)
        case .scanning, .disconnected, .bluetoothUnavailable:
            SearchStep()
        }
    }
}

// MARK: - Busca

private struct SearchStep: View {
    @Environment(BandController.self) private var band
    @State private var showsOthers = false

    private var isScanning: Bool { band.state == .scanning }
    private var candidates: [DiscoveredPeripheral] { band.discovered.filter { $0.hint > .unknown } }
    private var others: [DiscoveredPeripheral] { band.discovered.filter { $0.hint == .unknown } }

    var body: some View {
        if band.discovered.isEmpty && !isScanning {
            preparation
        } else {
            results
        }
        Button {
            band.startScan()
        } label: {
            BusyLabel(
                title: isScanning
                    ? "Buscando…" : band.discovered.isEmpty ? "Buscar pulseira" : "Buscar de novo",
                isBusy: isScanning)
        }
        .buttonStyle(.primaryAction)
        .disabled(isScanning)
        .accessibilityIdentifier("buscar")
    }

    @ViewBuilder private var preparation: some View {
        if band.state == .disconnected(.notFound) {
            EmptyMessage(
                symbol: "magnifyingglass", title: "Nenhum aparelho encontrado",
                detail:
                    "Confira se a pulseira está carregada e a menos de 1 metro. Se o QWatch Pro estiver aberto, feche-o: a pulseira aceita uma conexão por vez."
            )
        }
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                Text("Antes de buscar").font(Typography.section)
                step("1", "Feche o QWatch Pro. A pulseira conversa com um app por vez.").cascade(0)
                step("2", "Deixe a pulseira no pulso ou ao lado do iPhone, com bateria.").cascade(1)
                step("3", "Se o iOS perguntar, permita o uso do Bluetooth.").cascade(2)
            }
        }
        Text("O app só lê medições. Não atualiza o firmware, não apaga nada e não restaura a pulseira.")
            .font(.footnote)
            .foregroundStyle(Palette.secondaryText)
    }

    private func step(_ number: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
            Text(number)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Palette.accent)
                .frame(width: 16)
            Text(text).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var results: some View {
        if isScanning {
            VStack(spacing: Spacing.small) {
                Radar().frame(height: 190)
                Text("Procurando aparelhos por perto").font(.subheadline).foregroundStyle(Palette.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
        if !candidates.isEmpty {
            deviceCard(candidates)
        } else if !isScanning {
            Text(
                "Nenhum aparelho se anunciou como uma pulseira conhecida. Se você reconhecer a sua na lista abaixo, pode tentar: o app confere antes de aceitar."
            )
            .font(.subheadline)
            .foregroundStyle(Palette.secondaryText)
        }
        if !others.isEmpty {
            DisclosureGroup("Outros aparelhos por perto (\(others.count))", isExpanded: $showsOthers) {
                deviceCard(others).padding(.top, Spacing.small)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Palette.text)
        }
    }

    private func deviceCard(_ devices: [DiscoveredPeripheral]) -> some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(devices) { device in
                    VStack(spacing: 0) {
                        if device.id != devices.first?.id { Divided().padding(.leading, Spacing.page) }
                        DeviceRow(device: device) { band.connect(to: device) }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(Motion.standard, value: devices.map(\.id))
            .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
    }
}

private struct DeviceRow: View {
    let device: DiscoveredPeripheral
    let connect: () -> Void

    private var hint: String {
        if device.isConnectedToPhone { return "Conectado a outro app deste iPhone" }
        return switch device.hint {
        case .likely: "Provável pulseira"
        case .possible: "Possível pulseira"
        case .unknown: "Tipo desconhecido"
        }
    }

    var body: some View {
        Button(action: connect) {
            HStack(spacing: Spacing.medium) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name ?? "Sem nome").font(.body.weight(.semibold)).foregroundStyle(Palette.text)
                    Text(hint).font(.footnote).foregroundStyle(Palette.secondaryText)
                }
                Spacer()
                if let rssi = device.rssi {
                    SignalBars(rssi: rssi)
                }
                Text("Conectar").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
            }
            .padding(.horizontal, Spacing.page)
            .padding(.vertical, Spacing.regular)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!device.isConnectable)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dispositivo-\(device.name ?? "sem-nome")")
    }
}

/// Força do sinal em quatro barras.
private struct SignalBars: View {
    let rssi: Int

    private var level: Int {
        switch rssi {
        case (-60)...: 4
        case (-70)...: 3
        case (-82)...: 2
        default: 1
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...4, id: \.self) { bar in
                Capsule()
                    .fill(bar <= level ? Palette.text : Palette.raised)
                    .frame(width: 3, height: CGFloat(4 + bar * 3))
            }
        }
        .animation(Motion.gentle, value: level)
        .accessibilityElement()
        .accessibilityLabel("Sinal \(level) de 4")
    }
}

// MARK: - Conexão

private struct ConnectionProgress: View {
    @Environment(BandController.self) private var band
    let finish: () -> Void

    private enum Mark {
        case done, current, waiting

        /// Nulo enquanto a etapa está em andamento.
        var symbol: String? {
            switch self {
            case .done: "checkmark.circle.fill"
            case .current: nil
            case .waiting: "circle"
            }
        }
    }

    private var flow: DataFlow.Mode {
        switch stage {
        case 0, 1: .calling
        case 2: .receiving
        default: .done
        }
    }

    private var isIdentified: Bool { band.compatibility?.result(.battery) == .passed }

    private var stage: Int {
        switch band.state {
        case .connecting: 0
        case .connected: isIdentified ? 2 : 1
        case .identifyingProtocol: 1
        case .syncing: 2
        default: 3
        }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                DataFlow(mode: flow)
                Divided()
                row(0, "Conectar", "Ligação Bluetooth com a pulseira")
                row(1, "Identificar", "Conferir serviços e uma resposta válida de bateria")
                row(2, "Sincronizar", syncDetail)
                if case .syncing(let progress) = band.state {
                    ProgressLine(value: progress.fraction).transition(.opacity)
                }
            }
        }
        .sensoryFeedback(.success, trigger: stage) { _, new in new == 3 }
        if stage == 3 {
            if let report = band.compatibility { CompatibilityCard(report: report) }
            if band.allowsClockAdjustment == nil {
                ClockConsentCard().transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
            Button("Concluir", action: finish)
                .buttonStyle(.primaryAction)
                .accessibilityIdentifier("concluir-conexao")
        } else {
            Button("Cancelar") { band.disconnect() }
                .buttonStyle(.secondaryAction)
        }
    }

    private var syncDetail: String {
        if case .syncing(let progress) = band.state, let category = progress.category {
            return "Lendo: \(category.label)"
        }
        return stage == 3 ? "Histórico guardado neste iPhone" : "Trazer o histórico guardado na pulseira"
    }

    private func row(_ index: Int, _ title: String, _ detail: String) -> some View {
        let mark: Mark = index < stage ? .done : index == stage ? .current : .waiting
        return HStack(spacing: Spacing.medium) {
            StepMark(symbol: mark.symbol, color: mark == .done ? Palette.positive : Palette.tertiaryText)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(mark == .waiting ? Palette.secondaryText : Palette.text)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                    .contentTransition(.opacity)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(mark == .done ? "concluído" : mark == .current ? "em andamento" : "aguardando")
    }
}

/// Pedido de autorização para a única configuração que o app altera na pulseira.
struct ClockConsentCard: View {
    @Environment(BandController.self) private var band

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Label("Acertar o relógio da pulseira?", systemImage: "clock.arrow.circlepath")
                    .font(.body.weight(.semibold))
                Text(
                    "O relógio dela define o horário de cada medição. Se estiver errado, o seu histórico fica deslocado. Esta é a única configuração que o app muda, e só com a sua autorização."
                )
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
                HStack(spacing: Spacing.small) {
                    Button("Agora não") { answer(false) }
                        .buttonStyle(.secondaryAction)
                    Button("Acertar") { answer(true) }
                        .buttonStyle(.primaryAction)
                        .accessibilityIdentifier("acertar-relogio")
                }
            }
        }
    }

    private func answer(_ isAllowed: Bool) {
        withAnimation(Motion.standard) { band.setClockAdjustmentAllowed(isAllowed) }
    }
}

// MARK: - Quando algo impede

private struct PermissionHelp: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        EmptyMessage(
            symbol: "lock.fill", title: "O Bluetooth está sem permissão",
            detail: "Em Ajustes, ative Bluetooth para o \(AppIdentity.name). Depois volte e busque de novo."
        ) {
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.primaryAction)
        }
    }
}

private struct RadioHelp: View {
    let issue: BandConnectionState.RadioIssue

    var body: some View {
        if issue == .starting {
            HStack(spacing: Spacing.medium) {
                DaySpinner(size: 22)
                Text("Aguardando o Bluetooth do iPhone").foregroundStyle(Palette.secondaryText)
            }
        } else {
            EmptyMessage(
                symbol: "antenna.radiowaves.left.and.right.slash", title: "Bluetooth indisponível",
                detail: BandConnectionState.bluetoothUnavailable(issue).detail)
        }
    }
}

private struct CommunicationHelp: View {
    @Environment(BandController.self) private var band
    let message: String

    var body: some View {
        EmptyMessage(symbol: "exclamationmark.triangle", title: "A pulseira não respondeu", detail: message) {
            Button("Tentar de novo") { Task { await band.retry() } }
                .buttonStyle(.primaryAction)
            Button("Buscar outro aparelho") { band.startScan() }
                .buttonStyle(.secondaryAction)
        }
        Text("Se continuar, afaste e aproxime a pulseira, ou coloque-a no carregador por alguns segundos.")
            .font(.footnote)
            .foregroundStyle(Palette.secondaryText)
    }
}

private struct IncompatibleHelp: View {
    @Environment(BandController.self) private var band
    let reason: String

    var body: some View {
        EmptyMessage(symbol: "xmark.octagon", title: "Este aparelho não passou no exame", detail: reason) {
            NavigationLink("Rodar o teste guiado mesmo assim") { GuidedTestView() }
                .buttonStyle(.secondaryAction)
            Button("Escolher outro aparelho") { band.startScan() }
                .buttonStyle(.primaryAction)
        }
        if let report = band.compatibility { CompatibilityCard(report: report) }
    }
}

/// Veredito e as evidências que levaram a ele.
struct CompatibilityCard: View {
    let report: CompatibilityReport

    private var verdict: (symbol: String, tone: StatusLabel.Tone) {
        switch report.verdict {
        case .compatible: ("checkmark.seal.fill", .positive)
        case .partiallyCompatible: ("checkmark.seal", .caution)
        case .incompatible: ("xmark.seal.fill", .critical)
        case .inconclusive: ("questionmark.circle", .neutral)
        }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Label {
                    Text(report.verdict.label).font(Typography.section)
                } icon: {
                    VerdictSymbol(name: verdict.symbol, color: verdict.tone.color)
                }
                ForEach(Array(report.checks.enumerated()), id: \.element.id) { index, check in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                        Image(systemName: check.result.symbol)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(check.result.tone.color)
                            .frame(width: 18)
                            .accessibilityLabel(check.result.label)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(check.title).font(.subheadline)
                            Text(check.evidence).font(.caption).foregroundStyle(Palette.secondaryText)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .cascade(index + 1)
                }
            }
        }
    }
}

/// O selo do veredito pula e solta duas ondas ao aparecer.
private struct VerdictSymbol: View {
    let name: String
    let color: Color
    @Environment(\.isRevealed) private var isRevealed

    var body: some View {
        Image(systemName: name)
            .bouncesOnReveal()
            .foregroundStyle(color)
            .background { Ripple(isActive: isRevealed, color: color) }
    }
}

extension CompatibilityCheck.Result {
    var symbol: String {
        switch self {
        case .passed: "checkmark"
        case .failed: "xmark"
        case .notTested: "minus"
        }
    }

    var label: String {
        switch self {
        case .passed: "Passou"
        case .failed: "Falhou"
        case .notTested: "Não testado"
        }
    }

    var tone: StatusLabel.Tone {
        switch self {
        case .passed: .positive
        case .failed: .critical
        case .notTested: .neutral
        }
    }
}
