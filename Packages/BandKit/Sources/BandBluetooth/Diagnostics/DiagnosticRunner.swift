import BandCore
import BandProtocol
import Foundation

/// Teste guiado: executa em sequência tudo o que o app sabe pedir à pulseira e anota o que
/// realmente aconteceu. Não grava nada no banco de saúde.
///
/// Por padrão só envia consultas. Acertar o relógio e abrir sessão no canal detalhado alteram algo
/// na pulseira e dependem de `Options`, que a tela preenche com a autorização da pessoa.
public struct DiagnosticRunner: Sendable {
    public struct Options: Sendable {
        public var includesLiveHeartRate = true
        public var liveDuration: Duration = .seconds(30)
        public var adjustsClock = false
        public var opensDetailedSession = false

        public init() {}
    }

    private let session: BandSession
    private let clock: BandClock
    private let options: Options

    public init(session: BandSession, clock: BandClock = BandClock(), options: Options = .init()) {
        self.session = session
        self.clock = clock
        self.options = options
    }

    /// Roda até o fim mesmo que uma etapa falhe. Se a conexão cair, as etapas restantes ficam como
    /// "não executado" e o relatório sai assim mesmo.
    public func run(
        identity initialIdentity: BandIdentity, context: DiagnosticReport.Context,
        onStep: @escaping @Sendable (DiagnosticStep) -> Void
    ) async -> DiagnosticReport {
        let startedAt = clock.now()
        let firstLogEntry = session.log.revision
        session.log.record(.info, "Teste guiado iniciado")

        var steps: [DiagnosticStep] = []
        var identity = initialIdentity
        var report = CompatibilityReport(checks: [])
        var snapshot = GATTSnapshot(services: [])
        var isConnected = true

        for kind in DiagnosticStep.Kind.allCases {
            var step = DiagnosticStep(kind)
            if !isConnected || Task.isCancelled || !isEnabled(kind) {
                step.status = .skipped
                if kind == .clock, isConnected { step.notes = ["Depende da sua autorização."] }
                steps.append(step)
                onStep(step)
                continue
            }
            step.status = .running
            onStep(step)
            do {
                switch kind {
                case .structure:
                    snapshot = try await structure(&step)
                    report = CompatibilityEvaluator.evaluate(snapshot)
                case .identity:
                    identity = await identify(identity, &step)
                default:
                    try await execute(kind, &step)
                }
            } catch let error as BandSessionError {
                switch error {
                case .disconnected:
                    isConnected = false
                    step.status = .failed
                case .unsupported, .channelMissing: step.status = .unsupported
                case .timeout, .blocked, .transport: step.status = .failed
                }
                step.notes.append(error.message)
            } catch is CancellationError {
                step.status = .skipped
            } catch {
                step.status = .failed
                step.notes.append("Erro inesperado: \(error)")
            }
            update(&report, from: step)
            steps.append(step)
            onStep(step)
        }

        session.log.record(.info, "Teste guiado concluído: \(report.verdict.label)")
        return DiagnosticReport(
            context: context, startedAt: startedAt, finishedAt: clock.now(), identity: identity,
            snapshot: snapshot, compatibility: report, steps: steps, firstLogEntry: firstLogEntry)
    }

    private func isEnabled(_ kind: DiagnosticStep.Kind) -> Bool {
        switch kind {
        case .clock: options.adjustsClock
        case .live: options.includesLiveHeartRate
        default: true
        }
    }

    private func update(_ report: inout CompatibilityReport, from step: DiagnosticStep) {
        let subject: CompatibilityCheck.Subject
        switch step.kind {
        case .battery: subject = .battery
        case .heartRate, .activity, .stress, .heartRateVariability: subject = .history
        case .oxygenSaturation, .sleep: subject = .detailedHistory
        default: return
        }
        switch step.status {
        case .passed: report.update(subject, .passed, evidence: "\(step.kind.title): resposta decodificada")
        case .noData:
            if report.result(subject) != .failed {
                report.update(subject, .notTested, evidence: "\(step.kind.title): respondeu, sem dados guardados")
            }
        case .failed, .unsupported:
            // Um histórico que falhou não condena os outros: só vale se nenhum funcionar.
            if report.result(subject) == .notTested {
                report.update(subject, .failed, evidence: "\(step.kind.title): \(step.notes.last ?? "sem resposta")")
            }
        case .pending, .running, .skipped: break
        }
    }

    // MARK: Etapas

    private func structure(_ step: inout DiagnosticStep) async throws -> GATTSnapshot {
        let snapshot = try await session.prepare()
        let count = snapshot.services.reduce(0) { $0 + $1.characteristics.count }
        step.notes.append("\(snapshot.services.count) serviços, \(count) características")
        let hasCommand = await session.hasChannel(.command)
        let hasBulk = await session.hasChannel(.bulk)
        step.notes.append("Canal de comandos: \(hasCommand ? "presente" : "ausente")")
        step.notes.append("Canal detalhado: \(hasBulk ? "presente" : "ausente")")
        step.status = hasCommand ? .passed : .unsupported
        return snapshot
    }

    private func identify(_ known: BandIdentity, _ step: inout DiagnosticStep) async -> BandIdentity {
        var identity = known
        identity.manufacturer = await session.deviceInformation("2A29") ?? identity.manufacturer
        identity.hardwareRevision = await session.deviceInformation("2A27") ?? identity.hardwareRevision
        identity.firmwareRevision = await session.deviceInformation("2A26") ?? identity.firmwareRevision
        identity.softwareRevision = await session.deviceInformation("2A28") ?? identity.softwareRevision
        step.notes.append("Hardware: \(identity.hardwareRevision ?? "não informado")")
        step.notes.append("Firmware: \(identity.firmwareRevision ?? "não informado")")
        step.status = identity.hardwareRevision == nil && identity.firmwareRevision == nil ? .noData : .passed
        return identity
    }

    private func execute(_ kind: DiagnosticStep.Kind, _ step: inout DiagnosticStep) async throws {
        switch kind {
        case .structure, .identity: break
        case .battery: try await battery(&step)
        case .schedules: try await schedules(&step)
        case .heartRate: try await heartRate(&step)
        case .activity: try await activity(&step)
        case .stress: try await slots(.stress, &step)
        case .heartRateVariability: try await slots(.heartRateVariability, &step)
        case .oxygenSaturation: try await oxygen(&step)
        case .sleep: try await sleep(&step)
        case .clock: try await adjustClock(&step)
        case .live: try await live(&step)
        }
    }

    private func battery(_ step: inout DiagnosticStep) async throws {
        let battery = try await session.perform(.battery, collecting: QCBattery.collector)
        step.notes.append("\(battery.level)%\(battery.isCharging ? ", carregando" : "")")
        step.status = .passed
    }

    private func schedules(_ step: inout DiagnosticStep) async throws {
        var answered = 0
        for (label, request) in [
            ("FC", QCRequest.heartRateSchedule), ("SpO₂", .oxygenSchedule), ("Estresse", .stressSchedule),
            ("HRV", .hrvSchedule),
        ] {
            do {
                let schedule = try await session.perform(
                    request, collecting: QCSchedule.collector(command: request.opcode))
                let interval = schedule.intervalMinutes.map { ", a cada \($0) min" } ?? ""
                step.notes.append("\(label): \(schedule.isEnabled ? "ligada" : "desligada")\(interval)")
                answered += 1
            } catch BandSessionError.disconnected {
                throw BandSessionError.disconnected
            } catch let error as BandSessionError {
                step.notes.append("\(label): \(error.message)")
            }
        }
        step.status = answered > 0 ? .passed : .failed
    }

    private func heartRate(_ step: inout DiagnosticStep) async throws {
        var total = 0
        for (label, day) in days {
            let timeline = try await session.perform(
                .heartRateHistory(day: day), collecting: HeartRateHistoryCollector())
            total += timeline.points.count
            step.notes.append(
                "\(label): \(timeline.points.count) medições, grade de \(timeline.intervalMinutes) min"
                    + (timeline.isComplete ? "" : ", resposta incompleta"))
            if let reported = timeline.reportedDay, reported != day {
                step.notes.append("\(label): a pulseira devolveu o dia \(reported). O relógio dela pode estar errado.")
            }
            append(timeline, label: label, unit: "bpm", to: &step)
        }
        step.status = total > 0 ? .passed : .noData
    }

    private func activity(_ step: inout DiagnosticStep) async throws {
        var total = 0
        for (daysAgo, item) in days.enumerated() {
            let history = try await session.perform(
                .activityHistory(daysAgo: daysAgo), collecting: ActivityHistoryCollector())
            total += history.records.count
            step.notes.append(
                "\(item.label): \(history.records.count) registros de \(history.inferredRecordMinutes) min"
                    + (history.isComplete ? "" : ", resposta incompleta"))
            if let other = history.records.first(where: { $0.day != item.day }) {
                step.notes.append("\(item.label): registro do dia \(other.day). O relógio dela pode estar errado.")
            }
            let steps = history.records.reduce(0) { $0 + $1.steps }
            let meters = history.records.reduce(0) { $0 + $1.distanceMeters }
            let energy = history.records.reduce(0) { $0 + $1.kilocalories }
            if steps > 0 {
                step.readings.append(
                    .init("\(item.label), soma dos registros", "\(steps) passos, \(meters) m, \(Int(energy.rounded())) kcal"))
            }
        }
        if let today = try? await session.perform(.todaySummary, collecting: QCTodaySummary.collector) {
            step.notes.append("Totais de hoje: respondeu")
            step.readings.append(
                .init(
                    "Hoje, total da pulseira",
                    "\(today.steps) passos, \(today.distanceMeters) m, \(Int(today.kilocalories.rounded())) kcal"))
            total += 1
        } else {
            step.notes.append("Totais de hoje: sem resposta")
        }
        step.status = total > 0 ? .passed : .noData
    }

    private func slots(_ category: DataCategory, _ step: inout DiagnosticStep) async throws {
        var total = 0
        var layout: SlotHistoryCollector.Layout?
        // Ontem primeiro: é a resposta que revela o formato usado por esta pulseira.
        for (daysAgo, item) in days.enumerated().reversed() {
            let timeline =
                category == .stress
                ? try await session.perform(
                    .stressHistory(daysAgo: daysAgo),
                    collecting: SlotHistoryCollector.stress(daysAgo: daysAgo, knownLayout: layout))
                : try await session.perform(
                    .hrvHistory(daysAgo: daysAgo),
                    collecting: SlotHistoryCollector.hrv(daysAgo: daysAgo, knownLayout: layout))
            total += timeline.points.count
            step.notes.append(
                "\(item.label): \(timeline.points.count) medições, grade de \(timeline.intervalMinutes) min"
                    + (timeline.isComplete ? "" : ", resposta incompleta"))
            if daysAgo > 0, let inferred = timeline.layout {
                layout = inferred
                step.notes.append(
                    inferred == .dayEcho
                        ? "Formato: o primeiro byte repete o dia pedido (12 + 13 valores)"
                        : "Formato: sem eco do dia (13 valores por pacote)")
            }
            append(timeline, label: item.label, unit: category == .stress ? "" : "ms", to: &step)
        }
        step.status = total > 0 ? .passed : .noData
    }

    /// Lê direto. Só abre a sessão se a pulseira se calar e a pessoa tiver autorizado.
    private func detailed<C: ResponseCollector>(
        _ request: QCRequest, collecting collector: C, _ step: inout DiagnosticStep
    ) async throws -> C.Output {
        do {
            return try await session.perform(request, collecting: collector)
        } catch BandSessionError.timeout where options.opensDetailedSession {
            step.notes.append("Leitura direta: sem resposta")
            let confirmed = await session.openDetailedSession()
            step.notes.append("Abertura de sessão: \(confirmed ? "confirmada" : "sem confirmação")")
            let output = try await session.perform(request, collecting: collector)
            step.neededDetailedSession = true
            return output
        }
    }

    private func oxygen(_ step: inout DiagnosticStep) async throws {
        let days = try await detailed(.oxygenHistory, collecting: BulkCollector.oxygen, &step)
        let hours = days.reduce(0) { $0 + $1.hours.count }
        step.notes.append("\(days.count) dias, \(hours) horas com medição")
        for day in days.sorted(by: { $0.daysAgo < $1.daysAgo }).prefix(2) where !day.hours.isEmpty {
            let low = day.hours.map(\.minimum).min()!
            let high = day.hours.map(\.maximum).max()!
            step.readings.append(.init(Self.relative(day.daysAgo), "\(low)–\(high)%, \(day.hours.count) horas"))
        }
        step.status = hours > 0 ? .passed : .noData
    }

    private func sleep(_ step: inout DiagnosticStep) async throws {
        let nights = try await detailed(.sleepHistory, collecting: BulkCollector.sleep, &step)
        step.notes.append("\(nights.count) noites guardadas")
        for night in nights.sorted(by: { $0.daysAgo < $1.daysAgo }) {
            if night.unexplainedMinutes != 0 {
                step.notes.append(
                    "\(Self.relative(night.daysAgo)): soma dos estágios difere da duração em \(night.unexplainedMinutes) min")
            }
            if night.blocks.contains(where: { $0.stage == nil }) {
                step.notes.append("\(Self.relative(night.daysAgo)): código de estágio desconhecido")
            }
        }
        for night in nights.sorted(by: { $0.daysAgo < $1.daysAgo }).prefix(3) {
            func minutes(_ stage: SleepStage) -> Int {
                night.blocks.lazy.filter { $0.stage == stage }.reduce(0) { $0 + $1.minutes }
            }
            step.readings.append(
                .init(
                    "Acordou \(Self.relative(night.daysAgo).lowercased())",
                    "\(Self.clockText(night.startMinute))–\(Self.clockText(night.endMinute)); leve \(minutes(.light)), profundo \(minutes(.deep)), REM \(minutes(.rem)), acordado \(minutes(.awake)) min"
                ))
        }
        step.status = nights.isEmpty ? .noData : .passed
    }

    private func adjustClock(_ step: inout DiagnosticStep) async throws {
        let capabilities = try await session.perform(
            .setClock(clock.now(), timeZone: clock.timeZone()), collecting: QCCapabilities.collector)
        step.notes.append("Relógio acertado com o horário do iPhone")
        step.notes.append("Recursos declarados: \(HexText.string(capabilities.raw))")
        let names = [
            ("SpO₂", capabilities.oxygenSaturation), ("pressão arterial", capabilities.bloodPressure),
            ("temperatura", capabilities.temperature), ("sono detalhado", capabilities.detailedSleep),
            ("estresse", capabilities.stress), ("HRV", capabilities.heartRateVariability),
        ]
        step.notes.append("Declara: " + (names.filter(\.1).map(\.0).joined(separator: ", ")))
        step.status = .passed
    }

    private func live(_ step: inout DiagnosticStep) async throws {
        var estimator = LiveHeartRateEstimator()
        var values: [Int] = []
        var readings = 0
        var withValue = 0
        var withInterval = 0
        var notWorn = 0
        for try await reading in session.live(.heartRate, limit: options.liveDuration) {
            readings += 1
            if reading.value != nil { withValue += 1 }
            if reading.beatInterval != nil { withInterval += 1 }
            if reading.status == .notWorn { notWorn += 1 }
            if let bpm = estimator.observe(reading) { values.append(bpm) }
        }
        step.notes.append(
            "\(readings) leituras: \(withValue) com bpm pronto, \(withInterval) com intervalo entre batimentos")
        if notWorn > 0 { step.notes.append("\(notWorn) leituras avisaram pulseira fora do pulso") }
        if let last = values.last, let low = values.min(), let high = values.max() {
            step.readings.append(.init("Ao vivo", "\(last) bpm (entre \(low) e \(high))"))
        }
        step.status = !values.isEmpty ? .passed : readings > 0 ? .noData : .failed
        if readings == 0 { step.notes.append("Nenhuma leitura recebida") }
    }

    // MARK: Apoio

    private var days: [(label: String, day: LocalDay)] {
        let today = clock.today
        return [("Hoje", today), ("Ontem", today.adding(days: -1))]
    }

    private func append(_ timeline: QCTimeline, label: String, unit: String, to step: inout DiagnosticStep) {
        guard let last = timeline.points.last, let low = timeline.points.map(\.value).min(),
            let high = timeline.points.map(\.value).max()
        else { return }
        let average = Double(timeline.points.reduce(0) { $0 + $1.value }) / Double(timeline.points.count)
        let suffix = unit.isEmpty ? "" : " \(unit)"
        step.readings.append(
            .init(
                label,
                "média \(Int(average.rounded()))\(suffix), \(low)–\(high); última \(last.value)\(suffix) às \(Self.clockText(last.minute))"
            ))
    }

    static func relative(_ daysAgo: Int) -> String {
        switch daysAgo {
        case 0: "Hoje"
        case 1: "Ontem"
        default: "Há \(daysAgo) dias"
        }
    }

    static func clockText(_ minute: Int) -> String {
        let value = ((minute % 1_440) + 1_440) % 1_440
        func pad(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
        return "\(pad(value / 60)):\(pad(value % 60))"
    }
}
