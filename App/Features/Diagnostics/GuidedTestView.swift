import BandBluetooth
import BandCore
import BandSync
import SwiftUI

/// Teste guiado: mostra cada etapa enquanto acontece e, no fim, o relatório para compartilhar.
struct GuidedTestView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source

    @State private var options = DiagnosticRunner.Options()
    @State private var steps: [DiagnosticStep] = []
    @State private var result: Outcome?
    @State private var runTask: Task<Void, Never>?
    @State private var isConnecting = false

    private struct Outcome {
        let report: DiagnosticReport
        let summary: TextFile
        let complete: TextFile
    }

    private var isRunning: Bool { runTask != nil }

    var body: some View {
        Page {
            if source.isDemo { SimulatedNotice() }
            // Se a conexão cair no meio, as etapas continuam à vista até o relatório sair.
            if band.session == nil && result == nil && !isRunning {
                needsConnection
            } else {
                if steps.isEmpty { preparation }
                if let result { resultCards(result) }
                if !steps.isEmpty { stepList }
                action
            }
        }
        .navigationTitle("Teste guiado")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isRunning)
        .sheet(isPresented: $isConnecting) { ConnectView() }
        .onAppear {
            options.adjustsClock = band.allowsClockAdjustment == true
            options.opensDetailedSession = band.opensDetailedSession
        }
        .onDisappear { runTask?.cancel() }
    }

    private var needsConnection: some View {
        EmptyMessage(
            symbol: "sensor.tag.radiowaves.forward", title: "Conecte a pulseira primeiro",
            detail: "Feche o QWatch Pro, deixe a pulseira no pulso e conecte. Depois volte a esta tela."
        ) {
            Button("Buscar e conectar") { isConnecting = true }.buttonStyle(.primaryAction)
        }
    }

    // MARK: Antes

    private var preparation: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                Text("Antes de começar").font(Typography.section)
                Text(
                    "Use a pulseira no pulso, com bateria, e mantenha esta tela aberta. Se puder, deixe o QWatch Pro já sincronizado para comparar os valores depois."
                )
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
                Divided()
                Toggle(isOn: $options.includesLiveHeartRate) {
                    option("Medir a FC ao vivo", "Liga o sensor por até 30 segundos.")
                }
                Toggle(isOn: $options.adjustsClock) {
                    option(
                        "Acertar o relógio da pulseira",
                        "Grava a hora deste iPhone. A resposta também conta quais recursos ela tem.")
                }
                Toggle(isOn: $options.opensDetailedSession) {
                    option(
                        "Abrir sessão se sono e SpO₂ não responderem",
                        "Só é usado se a leitura direta falhar. Envia um nome neutro, sem dados seus.")
                }
            }
            .tint(Palette.accent)
        }
    }

    private func option(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.footnote).foregroundStyle(Palette.secondaryText)
        }
    }

    // MARK: Durante

    private var stepList: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                if isRunning { ProgressLine(value: doneShare).transition(.opacity) }
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    StepRow(step: step).cascade(index)
                }
            }
            .animation(Motion.standard, value: isRunning)
        }
    }

    /// Fração das etapas que já terminaram.
    private var doneShare: Double {
        let done = steps.filter { $0.status != .pending && $0.status != .running }.count
        return Double(done) / Double(max(1, steps.count))
    }

    @ViewBuilder private var action: some View {
        if isRunning {
            Button("Interromper") { runTask?.cancel() }.buttonStyle(.secondaryAction)
        } else {
            Button(startTitle) { start() }
                .buttonStyle(.primaryAction)
                .disabled(band.session == nil || band.state.isBusy)
                .accessibilityIdentifier("comecar-teste")
        }
    }

    private var startTitle: String {
        if band.state.isBusy { return "Aguarde a sincronização" }
        return steps.isEmpty ? "Começar teste" : "Testar de novo"
    }

    private func start() {
        withAnimation(Motion.standard) {
            result = nil
            steps = DiagnosticStep.Kind.allCases.map { DiagnosticStep($0) }
        }
        runTask = Task {
            await run()
            runTask = nil
        }
    }

    private func run() async {
        // Com a tela apagada o iOS reduz o Bluetooth do app; o teste precisa dela acesa.
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        // As etapas chegam de fora da tela; a fila preserva a ordem até aqui.
        let (updates, sender) = AsyncStream.makeStream(of: DiagnosticStep.self)
        let listener = Task {
            for await step in updates {
                guard let index = steps.firstIndex(where: { $0.kind == step.kind }) else { continue }
                withAnimation(Motion.standard) { steps[index] = step }
            }
        }
        let context = DiagnosticReport.Context(
            appName: AppIdentity.name, appVersion: "\(AppIdentity.version) (\(AppIdentity.build))",
            systemVersion: "iOS \(UIDevice.current.systemVersion)", isSimulated: source.isDemo)
        let report = await band.runDiagnostics(options: options, context: context) { sender.yield($0) }
        sender.finish()
        await listener.value

        guard let report else { return }
        let prefix = source.isDemo ? "SIMULADO-" : ""
        let day = LocalDay(report.startedAt, in: source.clock.timeZone()).isoString
        withAnimation(Motion.standard) {
            result = Outcome(
                report: report,
                summary: TextFile(
                    name: "\(prefix)relatorio-tecnico-\(day).txt",
                    text: report.text(includingHealthData: false, log: band.log)),
                complete: TextFile(
                    name: "\(prefix)relatorio-completo-\(day).txt",
                    text: report.text(includingHealthData: true, log: band.log)))
        }
    }

    // MARK: Depois

    private var detailedSessionOffer: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Sono e SpO₂ pedem uma sessão").font(Typography.section)
                Text(
                    "Esta pulseira só respondeu depois que o app se apresentou, com um nome neutro. Ligue para receber sono e SpO₂ também nas sincronizações."
                )
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
                Button("Usar nas sincronizações") { band.setDetailedSessionAllowed(true) }
                    .buttonStyle(.primaryAction)
            }
        }
    }

    @ViewBuilder private func resultCards(_ outcome: Outcome) -> some View {
        CompatibilityCard(report: outcome.report.compatibility)
            .accessibilityIdentifier("resultado-teste")
        if outcome.report.needsDetailedSession, !band.opensDetailedSession { detailedSessionOffer }
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Compartilhar relatório").font(Typography.section)
                Text("O arquivo só sai deste iPhone se você enviar.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                ShareLink(item: outcome.summary, preview: SharePreview(outcome.summary.name)) {
                    Text("Resumo técnico, sem medições")
                }
                .buttonStyle(.primaryAction)
                ShareLink(item: outcome.complete, preview: SharePreview(outcome.complete.name)) {
                    Text("Completo, com medições de saúde")
                }
                .buttonStyle(.secondaryAction)
            }
        }
    }
}

private struct StepRow: View {
    let step: DiagnosticStep

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            StepMark(
                symbol: step.status == .running ? nil : step.status.symbol, color: step.status.tone.color)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(step.kind.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(step.status.label).font(.caption).foregroundStyle(Palette.secondaryText)
                }
                ForEach(step.readings, id: \.self) { reading in
                    HStack(alignment: .firstTextBaseline) {
                        Text(reading.label).foregroundStyle(Palette.secondaryText)
                        Spacer()
                        Text(reading.value).multilineTextAlignment(.trailing)
                    }
                    .font(.footnote)
                }
                ForEach(step.notes, id: \.self) { note in
                    Text(note).font(.caption).foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension DiagnosticStep.Status {
    var symbol: String {
        switch self {
        case .pending: "circle"
        case .running: "circle.dotted"
        case .passed: "checkmark.circle.fill"
        case .noData: "tray"
        case .unsupported: "nosign"
        case .failed: "xmark.circle.fill"
        case .skipped: "minus.circle"
        }
    }

    var tone: StatusLabel.Tone {
        switch self {
        case .passed: .positive
        case .noData, .unsupported: .caution
        case .failed: .critical
        case .pending, .running, .skipped: .neutral
        }
    }
}

/// Texto compartilhado como arquivo `.txt`, criado só no momento do envio.
nonisolated struct TextFile: Transferable, Sendable {
    let name: String
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }
            .suggestedFileName { $0.name }
    }
}
