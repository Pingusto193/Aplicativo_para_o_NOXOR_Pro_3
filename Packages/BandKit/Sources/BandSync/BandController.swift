import BandBluetooth
import BandCore
import BandPersistence
import BandProtocol
import Foundation
import Observation

/// Medição sob demanda em andamento ou recém-terminada.
public struct LiveMeasurement: Hashable, Sendable {
    public enum Phase: Hashable, Sendable {
        /// O sensor ligou, mas ainda não há valor confiável.
        case searching
        case measuring
        case notWorn
        case finished
        case failed(String)
    }

    public var phase: Phase = .searching
    public var value: Int?
    /// Valores recentes, para o minigráfico.
    public var trail: [Int] = []
    public var startedAt: Date

    public init(startedAt: Date) { self.startedAt = startedAt }

    public var isActive: Bool {
        switch phase {
        case .searching, .measuring, .notWorn: true
        case .finished, .failed: false
        }
    }
}

/// Coordena a pulseira: rádio, busca, conexão, identificação, sincronização e reconexão.
/// É o único ponto que as telas usam para falar com o Bluetooth.
@MainActor
@Observable
public final class BandController {
    public private(set) var state: BandConnectionState = .bluetoothUnavailable(.starting)
    public private(set) var discovered: [DiscoveredPeripheral] = []
    public private(set) var identity: BandIdentity?
    public private(set) var battery: BatteryReading?
    public private(set) var snapshot: GATTSnapshot?
    public private(set) var compatibility: CompatibilityReport?
    /// Recursos declarados pela pulseira; só chegam quando o relógio é acertado.
    public private(set) var capabilities: QCCapabilities?
    public private(set) var live: LiveMeasurement?
    public private(set) var lastRun: SyncRun?
    public private(set) var lastSync: Date?
    public private(set) var dataRevision = 0
    /// Verdadeiro depois que o app pediu acesso ao Bluetooth.
    public private(set) var isActive = false
    public private(set) var rememberedBand: RememberedBand?
    public private(set) var allowsClockAdjustment: Bool?
    /// Autorização para abrir sessão no canal detalhado, quando esta pulseira exigir.
    public private(set) var opensDetailedSession: Bool
    /// Conexão de pé, inclusive com um dispositivo reprovado no exame de compatibilidade.
    public private(set) var session: BandSession?

    @ObservationIgnored public let log: BandLog
    @ObservationIgnored private let central: any BluetoothCentral
    @ObservationIgnored private let store: HealthStore
    @ObservationIgnored private let preferences: any BandPreferences
    @ObservationIgnored private let clock: BandClock
    @ObservationIgnored private let timing: BandSession.Timing
    @ObservationIgnored private let keepAwake: KeepAwake
    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private var machine = BandStateMachine()
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var connectionTask: Task<Void, Never>?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    @ObservationIgnored private var currentPeripheral: UUID?
    /// Último aparelho escolhido, lembrado ou não: é o que "tentar de novo" repete.
    @ObservationIgnored private var lastAttempt: (id: UUID, name: String?)?
    @ObservationIgnored private var driver: (any BandDriver)?
    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var wantsScan = false
    @ObservationIgnored private var isRadioReady = false
    /// O tipo do banco decide a procedência: um controlador ligado à pulseira simulada só consegue
    /// gravar no banco demonstrativo, com o rótulo demonstrativo.
    @ObservationIgnored private let historyOrigin: DataOrigin
    @ObservationIgnored private let liveOrigin: DataOrigin

    /// Pede ao sistema para não suspender o app no meio de um trabalho. Devolve o que o libera.
    public typealias KeepAwake = @MainActor () -> @MainActor () -> Void

    static let scanDuration: Duration = .seconds(20)
    /// Quantas vezes, durante a busca, o app pergunta pelas pulseiras já conectadas ao iPhone.
    static let connectedChecks = 5

    public init(
        central: any BluetoothCentral, store: HealthStore, preferences: any BandPreferences,
        clock: BandClock = BandClock(), timing: BandSession.Timing = .standard, log: BandLog = BandLog(),
        keepAwake: @escaping KeepAwake = { {} }
    ) {
        self.central = central
        self.store = store
        self.preferences = preferences
        self.clock = clock
        self.timing = timing
        self.log = log
        self.keepAwake = keepAwake
        self.engine = SyncEngine(store: store, clock: clock)
        self.historyOrigin = store.kind == .demo ? .demo : .deviceHistory
        self.liveOrigin = store.kind == .demo ? .demo : .deviceLive
        self.rememberedBand = preferences.rememberedBand
        self.allowsClockAdjustment = preferences.allowsClockAdjustment
        self.opensDetailedSession = preferences.opensDetailedSession
        machine.restingReason = preferences.rememberedBand == nil ? .neverPaired : restingReason
        // Antes de pedir o Bluetooth, a tela já mostra a situação de repouso.
        state = .disconnected(machine.restingReason)
    }

    /// Resumo para as telas que só precisam mostrar a pulseira.
    public var status: BandStatus {
        BandStatus(
            state: state, name: identity?.advertisedName ?? rememberedBand?.name, battery: battery,
            lastSync: lastSync, hardwareRevision: identity?.hardwareRevision,
            firmwareRevision: identity?.firmwareRevision)
    }

    /// Última situação conhecida, lida do banco. Funciona sem Bluetooth.
    public func loadLastKnownStatus() async {
        let storedIdentity = try? await store.latestBand()
        let storedBattery = try? await store.latestBattery()
        lastSync = (try? await store.lastSuccessfulSync()) ?? lastSync
        lastRun = (try? await store.syncRuns(limit: 1))?.first ?? lastRun
        if identity == nil { identity = storedIdentity }
        if battery == nil { battery = storedBattery }
    }

    /// Encerra tudo o que este controlador mantém em andamento. Depois disso ele não deve mais ser
    /// usado. Necessário ao trocar de cenário demonstrativo, quando o controlador é substituído.
    public func shutdown() {
        eventTask?.cancel()
        scanTask?.cancel()
        let id = currentPeripheral
        dropSession()
        if let id { central.disconnect(from: id) }
        central.stopScan()
    }

    private var restingReason: BandConnectionState.DisconnectReason {
        guard let rememberedBand else { return .neverPaired }
        return rememberedBand.reconnectsAutomatically ? .waitingForBand : .byUser
    }

    @discardableResult
    private func apply(_ event: BandStateMachine.Event) -> Bool {
        let accepted = machine.handle(event)
        if state != machine.state { state = machine.state }
        return accepted
    }

    // MARK: Rádio

    /// Liga o Bluetooth do app. Na primeira vez o iOS mostra o pedido de permissão, por isso só
    /// deve ser chamado quando a pessoa decidir conectar ou já tiver uma pulseira escolhida.
    public func activate() {
        guard !isActive else { return }
        isActive = true
        log.record(.info, "Bluetooth ativado pelo app")
        let events = central.events
        eventTask = Task { [weak self] in
            for await event in events { self?.handle(event) }
        }
        central.activate()
    }

    private func handle(_ event: CentralEvent) {
        switch event {
        case .radioChanged(let radio):
            log.record(.info, "Rádio: \(radio.rawValue)")
            machine.restingReason = restingReason
            if radio != .poweredOn { dropSession() }
            apply(.radioChanged(radio))
            isRadioReady = radio == .poweredOn
            guard isRadioReady else { return }
            if wantsScan { startScan() } else { reconnectIfNeeded() }

        case .discovered(let peripheral):
            add(peripheral)

        case .restored(let ids):
            log.record(.info, "iOS restaurou \(ids.count) conexão(ões)")

        case .disconnected(let id, let message):
            guard id == currentPeripheral else { return }
            log.record(.info, "Desconectado" + (message.map { ": \($0)" } ?? ""))
            dropSession()
            apply(.linkLost(restingReason))
            reconnectIfNeeded()
        }
    }

    private func dropSession() {
        connectionTask?.cancel()
        connectionTask = nil
        liveTask?.cancel()
        noticeTask?.cancel()
        currentPeripheral = nil
        driver = nil
        if let session { Task { await session.close() } }
        session = nil
        if live?.isActive == true { live?.phase = .failed(BandSessionError.disconnected.message) }
    }

    // MARK: Busca

    /// Pode ser chamado antes de o Bluetooth estar pronto: a busca começa assim que a pessoa
    /// responder ao pedido de permissão.
    public func startScan() {
        activate()
        // Uma conexão que não serviu continua de pé para o diagnóstico; enquanto durar, a pulseira
        // não anuncia e não seria encontrada.
        switch state {
        case .incompatible, .communicationError: releaseConnection()
        default: break
        }
        guard apply(.scanStarted) else {
            wantsScan = !isRadioReady
            return
        }
        wantsScan = false
        discovered.removeAll()
        addConnectedToPhone()
        central.startScan()
        scanTask?.cancel()
        scanTask = Task { [weak self] in
            for _ in 0..<Self.connectedChecks {
                guard (try? await Task.sleep(for: Self.scanDuration / Self.connectedChecks)) != nil
                else { return }
                self?.addConnectedToPhone()
            }
            self?.stopScan()
        }
    }

    /// Uma pulseira conectada ao iPhone, pelo QWatch Pro ou pelo próprio iOS, não se anuncia: ela
    /// só aparece por esta consulta. Ela pode se conectar no meio da busca.
    private func addConnectedToPhone() {
        for peripheral in central.peripheralsConnectedToPhone() { add(peripheral) }
    }

    public func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        central.stopScan()
        machine.restingReason = restingReason
        apply(.scanEnded(foundAny: !discovered.isEmpty))
    }

    private func add(_ peripheral: DiscoveredPeripheral) {
        if let index = discovered.firstIndex(where: { $0.id == peripheral.id }) {
            var merged = peripheral
            merged.name = peripheral.name ?? discovered[index].name
            if merged.advertisedServices.isEmpty {
                merged.advertisedServices = discovered[index].advertisedServices
            }
            merged.isConnectedToPhone = peripheral.isConnectedToPhone || discovered[index].isConnectedToPhone
            discovered[index] = merged
        } else {
            discovered.append(peripheral)
        }
        // Mais prováveis primeiro; depois, sinal mais forte. A ordem não muda a cada pacote,
        // para a lista não "pular" sob o dedo.
        discovered.sort { lhs, rhs in
            if lhs.hint != rhs.hint { return lhs.hint > rhs.hint }
            let left = (lhs.rssi ?? 0) / 12
            let right = (rhs.rssi ?? 0) / 12
            return left != right ? left > right : lhs.id.uuidString < rhs.id.uuidString
        }
    }

    // MARK: Conexão

    public func connect(to peripheral: DiscoveredPeripheral) {
        if case .scanning = state { stopScan() }
        if var band = rememberedBand, band.id == peripheral.id {
            band.reconnectsAutomatically = true
            remember(band)
        }
        establish(peripheral.id, name: peripheral.name, isAutomatic: false)
    }

    /// Volta à pulseira já escolhida, com uma conexão nova.
    public func reconnect() {
        guard var band = rememberedBand else { return }
        band.reconnectsAutomatically = true
        remember(band)
        activate()
        guard isRadioReady else { return }
        if session != nil { releaseConnection() }
        apply(.linkLost(restingReason))
        reconnectIfNeeded()
    }

    /// Repete o que falhou: a sincronização, se a pulseira já foi identificada; senão, a conexão.
    public func retry() async {
        if driver != nil {
            await sync(trigger: .manual)
        } else if let lastAttempt, isRadioReady {
            establish(lastAttempt.id, name: lastAttempt.name, isAutomatic: false)
        } else {
            startScan()
        }
    }

    /// Chamado quando o app volta à frente: refaz a conexão que falhou e sincroniza se já faz tempo.
    public func resume(syncingAfter interval: TimeInterval) async {
        guard isActive, isRadioReady else { return }
        if driver != nil { return await syncIfStale(after: interval) }
        if case .communicationError = state, rememberedBand?.reconnectsAutomatically == true {
            releaseConnection()
        }
        reconnectIfNeeded()
    }

    /// Solta a conexão atual, ou desiste de esperar por ela, sem esquecer a pulseira lembrada.
    private func releaseConnection() {
        let id = currentPeripheral
        dropSession()
        if let id { central.disconnect(from: id) }
        machine.restingReason = restingReason
        apply(.linkLost(restingReason))
    }

    private func reconnectIfNeeded() {
        guard let band = rememberedBand, band.reconnectsAutomatically, currentPeripheral == nil else { return }
        // O iOS mantém o pedido pendente e conecta quando a pulseira aparecer: não é preciso
        // ficar buscando nem gastar bateria com novas tentativas.
        establish(band.id, name: band.name, isAutomatic: true)
    }

    private func establish(_ id: UUID, name: String?, isAutomatic: Bool) {
        if session != nil || (currentPeripheral != nil && currentPeripheral != id) { releaseConnection() }
        connectionTask?.cancel()
        currentPeripheral = id
        lastAttempt = (id, name)
        connectionTask = Task { [weak self] in
            await self?.runConnection(id, name: name, isAutomatic: isAutomatic)
        }
    }

    private func runConnection(_ id: UUID, name: String?, isAutomatic: Bool) async {
        do {
            let link: any PeripheralLink
            if isAutomatic {
                link = try await central.connect(to: id)
                apply(.connectionStarted)
            } else {
                apply(.connectionStarted)
                let central = central
                link = try await withDeadline(timing.connection) { try await central.connect(to: id) }
            }
            try Task.checkCancellation()
            apply(.connectionEstablished)
            let release = keepAwake()
            defer { release() }
            try await identify(link, name: name)
        } catch is CancellationError {
            log.record(.info, "Conexão cancelada")
        } catch {
            guard currentPeripheral == id, !Task.isCancelled else { return }
            log.record(.failure, "Falha ao conectar: \(Self.message(for: error))")
            apply(.operationFailed(message: Self.message(for: error)))
            if session == nil {
                currentPeripheral = nil
                central.disconnect(from: id)
            }
        }
    }

    /// Exame de compatibilidade: estrutura GATT primeiro, depois uma resposta válida de bateria.
    private func identify(_ link: any PeripheralLink, name: String?) async throws {
        let session = BandSession(link: link, timing: timing, log: log)
        self.session = session
        apply(.identificationStarted)

        let snapshot = try await session.prepare()
        self.snapshot = snapshot
        var report = CompatibilityEvaluator.evaluate(snapshot)
        compatibility = report

        var identity = BandIdentity(peripheralID: link.peripheralID, advertisedName: name)
        identity.manufacturer = await session.deviceInformation("2A29")
        identity.hardwareRevision = await session.deviceInformation("2A27")
        identity.firmwareRevision = await session.deviceInformation("2A26")
        identity.softwareRevision = await session.deviceInformation("2A28")
        self.identity = identity

        guard report.result(.commandChannel) == .passed else {
            apply(
                .identificationRejected(
                    reason: "Este dispositivo não oferece o canal de comandos que o app conhece."))
            return
        }

        let driver = QCBandDriver(
            session: session, origin: historyOrigin, opensDetailedSession: opensDetailedSession)
        do {
            let reading = try await readBattery(with: driver)
            battery = reading
            report.update(.battery, .passed, evidence: "Resposta válida: \(reading.level)%")
            compatibility = report
            try await store.save(reading)
        } catch let error as BandSessionError where error != .disconnected {
            // Uma pulseira que já funcionou antes não vira "incompatível" por uma falha passageira.
            if rememberedBand?.id == link.peripheralID { throw error }
            report.update(.battery, .failed, evidence: error.message)
            compatibility = report
            apply(
                .identificationRejected(
                    reason: "Os serviços existem, mas a pulseira não respondeu como o app espera."))
            return
        }

        identity.protocolID = driver.protocolID
        self.identity = identity
        self.driver = driver
        try await store.save(identity, seenAt: clock.now())
        remember(RememberedBand(id: link.peripheralID, name: name ?? rememberedBand?.name))
        apply(.identificationSucceeded)
        listen(to: session)

        if allowsClockAdjustment == true { await adjustClock() }
        await sync(trigger: .automatic)
    }

    /// Logo depois de conectar, algumas pulseiras ignoram o primeiro pedido: tenta duas vezes.
    private func readBattery(with driver: any BandDriver) async throws -> BatteryReading {
        do {
            return try await driver.readBattery(clock: clock)
        } catch BandSessionError.timeout {
            return try await driver.readBattery(clock: clock)
        }
    }

    private func remember(_ band: RememberedBand?) {
        preferences.rememberedBand = band
        rememberedBand = band
        machine.restingReason = restingReason
    }

    /// Desconecta a pedido da pessoa; o app não tenta reconectar sozinho.
    public func disconnect() {
        if var band = rememberedBand {
            band.reconnectsAutomatically = false
            remember(band)
        }
        releaseConnection()
    }

    /// Esquece a pulseira. O histórico já gravado continua no aparelho.
    public func forgetBand() {
        disconnect()
        remember(nil)
        lastAttempt = nil
        identity = nil
        battery = nil
        snapshot = nil
        compatibility = nil
        capabilities = nil
        apply(.linkLost(.neverPaired))
    }

    /// Chamado depois que a pessoa apaga todos os dados.
    public func dataWasDeleted() {
        lastSync = nil
        lastRun = nil
        dataRevision += 1
    }

    // MARK: Sincronização

    public func sync(trigger: SyncRun.Trigger) async {
        guard let driver, !isSyncing else { return }
        guard apply(.syncStarted(SyncProgress())) else { return }
        isSyncing = true
        let release = keepAwake()
        defer {
            isSyncing = false
            release()
        }
        do {
            let run = try await engine.sync(with: driver, trigger: trigger) { progress in
                Task { @MainActor [weak self] in self?.apply(.syncAdvanced(progress)) }
            }
            lastRun = run
            updateCompatibility(from: run)
            battery = (try? await store.latestBattery()) ?? battery
            dataRevision += 1
            switch run.outcome {
            case .succeeded, .partial:
                let finished = run.finishedAt ?? clock.now()
                lastSync = finished
                apply(.syncFinished(finished))
            case .failed, .cancelled, .running:
                apply(.operationFailed(message: run.message ?? "A sincronização foi interrompida."))
            }
        } catch {
            log.record(.failure, "Erro ao gravar: \(error)")
            apply(.operationFailed(message: "Não foi possível gravar os dados neste iPhone."))
        }
    }

    /// Atualização pedida pela pessoa, em qualquer tela.
    public func refresh() async {
        if case .communicationError = state { await retry() } else { await sync(trigger: .manual) }
    }

    /// Sincroniza apenas se a última vez já faz algum tempo.
    public func syncIfStale(
        after interval: TimeInterval, trigger: SyncRun.Trigger = .automatic
    ) async {
        if let lastSync, clock.now().timeIntervalSince(lastSync) < interval { return }
        await sync(trigger: trigger)
    }

    private func updateCompatibility(from run: SyncRun) {
        guard var report = compatibility else { return }
        let regular: Set<DataCategory> = [.heartRate, .activity, .heartRateVariability, .stress]
        let detailed: Set<DataCategory> = [.oxygenSaturation, .sleep]
        for (subject, categories) in [
            (CompatibilityCheck.Subject.history, regular), (.detailedHistory, detailed),
        ] {
            let items = run.items.filter { categories.contains($0.category) }
            let decoded = items.filter { [.updated, .partial].contains($0.outcome) }
            if !decoded.isEmpty {
                report.update(
                    subject, .passed,
                    evidence: "Lidos: " + decoded.map(\.category.label).joined(separator: ", "))
            } else if items.contains(where: { $0.outcome == .empty }) {
                report.update(subject, .notTested, evidence: "A pulseira respondeu, mas sem dados guardados")
            } else if let failure = items.first(where: { [.failed, .unsupported].contains($0.outcome) }) {
                report.update(subject, .failed, evidence: failure.message ?? "Sem resposta")
            }
        }
        compatibility = report
    }

    private func listen(to session: BandSession) {
        noticeTask?.cancel()
        let notices = session.notices
        noticeTask = Task { [weak self] in
            for await notice in notices {
                guard let self else { return }
                switch notice {
                case .battery(let level, let isCharging):
                    let reading = BatteryReading(
                        date: self.clock.now(), level: level, isCharging: isCharging,
                        origin: self.historyOrigin)
                    self.battery = reading
                    try? await self.store.save(reading)
                case .newHeartRateData, .newOxygenData, .newActivityData:
                    // O aviso acorda o app em segundo plano; aproveita para buscar o que há de novo.
                    await self.syncIfStale(after: 15 * 60, trigger: .background)
                case .liveActivity, .other:
                    break
                }
            }
        }
    }

    // MARK: Ações na pulseira

    /// Registra a decisão da pessoa sobre o relógio e, se autorizada, aplica na hora.
    public func setClockAdjustmentAllowed(_ allowed: Bool) {
        preferences.allowsClockAdjustment = allowed
        allowsClockAdjustment = allowed
        if allowed, session != nil { Task { await adjustClock() } }
    }

    /// Vale a partir da próxima conexão ou sincronização.
    public func setDetailedSessionAllowed(_ allowed: Bool) {
        preferences.opensDetailedSession = allowed
        opensDetailedSession = allowed
        if let session, driver != nil {
            driver = QCBandDriver(
                session: session, origin: historyOrigin, opensDetailedSession: allowed)
        }
    }

    @discardableResult
    public func adjustClock() async -> Bool {
        guard allowsClockAdjustment == true, let session else { return false }
        do {
            capabilities = try await session.perform(
                .setClock(clock.now(), timeZone: clock.timeZone()), collecting: QCCapabilities.collector)
            return true
        } catch {
            log.record(.warning, "Relógio não ajustado: \(Self.message(for: error))")
            return false
        }
    }

    public func findBand() async {
        _ = try? await session?.send(.findDevice)
    }

    /// Mede a frequência cardíaca agora. Para sozinho em 2 minutos.
    public func startLiveHeartRate(limit: Duration = .seconds(120)) {
        guard let session, live?.isActive != true else { return }
        live = LiveMeasurement(startedAt: clock.now())
        liveTask = Task { [weak self] in
            var estimator = LiveHeartRateEstimator()
            do {
                for try await reading in session.live(.heartRate, limit: limit) {
                    guard let self, !Task.isCancelled else { break }
                    self.receive(reading, bpm: estimator.observe(reading))
                }
                await self?.finishLive()
            } catch {
                self?.live?.phase = .failed(Self.message(for: error))
            }
        }
    }

    public func stopLiveHeartRate() {
        liveTask?.cancel()
        liveTask = nil
        Task { await finishLive() }
    }

    private func receive(_ reading: QCLiveReading, bpm: Int?) {
        guard live?.isActive == true else { return }
        if reading.status == .notWorn {
            live?.phase = .notWorn
        } else if let bpm {
            live?.phase = .measuring
            live?.value = bpm
            live?.trail.append(bpm)
            if let count = live?.trail.count, count > 60 { live?.trail.removeFirst(count - 60) }
        } else if live?.value == nil {
            live?.phase = .searching
        }
    }

    private func finishLive() async {
        guard let measurement = live, measurement.isActive else { return }
        live?.phase = .finished
        guard let value = measurement.value else { return }
        let sample = MetricSample(
            metric: .heartRate, start: clock.now(), value: Double(value), timeZone: clock.timeZone(),
            origin: liveOrigin)
        _ = try? await store.save([sample])
        dataRevision += 1
    }

    public func dismissLive() {
        if live?.isActive != true { live = nil }
    }

    // MARK: Diagnóstico

    /// Roda o teste guiado sobre a conexão atual, compatível ou não.
    public func runDiagnostics(
        options: DiagnosticRunner.Options, context: DiagnosticReport.Context,
        onStep: @escaping @Sendable (DiagnosticStep) -> Void
    ) async -> DiagnosticReport? {
        guard let session else { return nil }
        stopLiveHeartRate()
        let runner = DiagnosticRunner(session: session, clock: clock, options: options)
        let identity = identity ?? BandIdentity(peripheralID: session.peripheralID)
        let report = await runner.run(identity: identity, context: context, onStep: onStep)
        if !report.compatibility.checks.isEmpty { compatibility = report.compatibility }
        return report
    }

    private static func message(for error: any Error) -> String {
        switch error {
        case let error as BandSessionError: error.message
        case is DeadlineExceeded: "A pulseira não respondeu a tempo. Aproxime-a do iPhone."
        case TransportError.bluetoothUnavailable: "O Bluetooth do iPhone está indisponível."
        case TransportError.peripheralNotFound: "O iPhone não reconhece mais esta pulseira. Busque novamente."
        case TransportError.connectionFailed(let detail): "Não foi possível conectar: \(detail)"
        case TransportError.disconnected: BandSessionError.disconnected.message
        default: "Erro inesperado: \(error.localizedDescription)"
        }
    }
}

/// Fonte de dados reais: banco em arquivo alimentado pela pulseira.
@MainActor
@Observable
public final class BluetoothDataProvider: HealthDataProvider {
    public let isDemo = false
    public let controller: BandController
    @ObservationIgnored public let store: HealthStore
    @ObservationIgnored public let clock: BandClock

    public init(controller: BandController, store: HealthStore, clock: BandClock = BandClock()) {
        self.controller = controller
        self.store = store
        self.clock = clock
    }

    public var dataRevision: Int { controller.dataRevision }

    public var status: BandStatus { controller.status }

    public func refresh() async { await controller.refresh() }
}
