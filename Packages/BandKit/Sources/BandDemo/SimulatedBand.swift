import BandBluetooth
import BandCore
import BandProtocol
import Foundation

/// Conteúdo de uma pulseira simulada, no formato em que ela o guardaria.
public struct SimulatedBandContent: Sendable {
    public struct Night: Sendable {
        public var daysAgo: Int
        public var startMinute: Int
        public var endMinute: Int
        public var blocks: [(code: UInt8, minutes: UInt8)]

        public init(daysAgo: Int, startMinute: Int, endMinute: Int, blocks: [(code: UInt8, minutes: UInt8)]) {
            self.daysAgo = daysAgo
            self.startMinute = startMinute
            self.endMinute = endMinute
            self.blocks = blocks
        }
    }

    public struct ActivityRecord: Sendable {
        public var quarter: Int
        public var steps: Int
        public var centikilocalories: Int
        public var meters: Int

        public init(quarter: Int, steps: Int, centikilocalories: Int, meters: Int) {
            self.quarter = quarter
            self.steps = steps
            self.centikilocalories = centikilocalories
            self.meters = meters
        }
    }

    public var today: LocalDay
    public var battery = 76
    public var isCharging = false
    /// Posição de 5 minutos → bpm.
    public var heartRate: [LocalDay: [Int: UInt8]] = [:]
    /// Posição de 30 minutos → valor.
    public var stress: [LocalDay: [Int: UInt8]] = [:]
    public var hrv: [LocalDay: [Int: UInt8]] = [:]
    public var activity: [LocalDay: [ActivityRecord]] = [:]
    /// Hora → (mínima, máxima).
    public var oxygen: [LocalDay: [Int: (UInt8, UInt8)]] = [:]
    public var nights: [Night] = []

    public init(today: LocalDay) { self.today = today }

    /// Converte o histórico demonstrativo para o formato da pulseira.
    public init(dataset: DemoDataset, today: LocalDay, days: Int = 7) {
        self.init(today: today)
        let range = DayRange(endingAt: today, count: days)
        for sample in dataset.samples where range.contains(sample.day) {
            let value = UInt8(clamping: Int(sample.value))
            switch sample.metric {
            case .heartRate: heartRate[sample.day, default: [:]][sample.minuteOfDay / 5] = value
            case .stress: stress[sample.day, default: [:]][sample.minuteOfDay / 30] = value
            case .heartRateVariability: hrv[sample.day, default: [:]][sample.minuteOfDay / 30] = value
            case .oxygenSaturation:
                oxygen[sample.day, default: [:]][sample.minuteOfDay / 60] = (
                    UInt8(clamping: Int(sample.minimum ?? sample.value)),
                    UInt8(clamping: Int(sample.maximum ?? sample.value))
                )
            }
        }
        for interval in dataset.activity where range.contains(interval.day) {
            activity[interval.day, default: []].append(
                ActivityRecord(
                    quarter: interval.minuteOfDay / 15, steps: interval.steps,
                    centikilocalories: Int((interval.activeEnergy * 100).rounded()),
                    meters: Int(interval.distanceMeters)))
        }
        for session in dataset.sleep where range.contains(session.day) && !session.isNap {
            nights.append(
                Night(
                    daysAgo: session.day.days(until: today), startMinute: session.startMinute,
                    endMinute: session.endMinute,
                    blocks: session.segments.map { segment in
                        let code: UInt8 =
                            switch segment.stage {
                            case .light: 2
                            case .deep: 3
                            case .rem: 4
                            case .awake: 5
                            }
                        return (code, UInt8(clamping: segment.minutes))
                    }))
        }
    }
}

/// Defeitos que os testes provocam de propósito.
public struct SimulatedBandFaults: Sendable {
    public enum Structure: Sendable {
        case family
        /// Só o canal de 16 bytes: sem sono nem SpO₂.
        case commandChannelOnly
        /// Um dispositivo qualquer, sem os serviços da família.
        case unrelated
    }

    public var structure: Structure = .family
    public var unsupportedCommands: Set<UInt8> = []
    public var silentCommands: Set<UInt8> = []
    /// Respondem com a soma de verificação errada.
    public var garbledCommands: Set<UInt8> = []
    /// Índices (0 = primeiro) de pacotes que se perdem, por comando.
    public var droppedPackets: [UInt8: Set<Int>] = [:]
    /// Cai depois de receber esta quantidade de escritas.
    public var disconnectAfterWrites: Int?
    /// Só libera o canal detalhado depois da abertura de sessão.
    public var bulkRequiresSession = false
    /// O canal detalhado existe, mas recusa a assinatura das notificações.
    public var refusesBulkNotifications = false
    /// Só aceita escrita com confirmação.
    public var requiresAcknowledgedWrites = false
    /// Tamanho dos pedaços em que os quadros longos são entregues.
    public var bulkFragmentSize = 20
    /// Medição ao vivo só com intervalo entre batimentos, como em alguns firmwares reais.
    public var liveSendsOnlyBeatIntervals = true
    /// Estresse e HRV sem o eco do dia no primeiro pacote (formato alternativo documentado).
    public var usesPlainSlotLayout = false

    public init() {}
}

/// Pulseira simulada: responde byte a byte como a família documentada em docs/BLE_PROTOCOL.md.
///
/// Serve para testes automatizados e para mostrar as telas de diagnóstico sem hardware.
/// Funcionar aqui **não** é evidência de compatibilidade com a NOXOR Pro 3.
public final class SimulatedBand: PeripheralLink, @unchecked Sendable {
    public let peripheralID: UUID
    public let incoming: AsyncStream<IncomingValue>

    private let continuation: AsyncStream<IncomingValue>.Continuation
    private let lock = NSLock()
    private var content: SimulatedBandContent
    private let faults: SimulatedBandFaults
    private let replyDelay: Duration
    private var writes: [[UInt8]] = []
    private var acknowledgedWrites = 0
    private var isConnected = true
    private var isSessionOpen = false
    private var liveTask: Task<Void, Never>?

    public init(
        id: UUID = UUID(), content: SimulatedBandContent, faults: SimulatedBandFaults = .init(),
        replyDelay: Duration = .zero
    ) {
        self.peripheralID = id
        self.content = content
        self.faults = faults
        self.replyDelay = replyDelay
        (incoming, continuation) = AsyncStream.makeStream()
    }

    deinit { continuation.finish() }

    /// Tudo o que o app escreveu, na ordem. Os testes conferem que nada indevido foi enviado.
    public var receivedWrites: [[UInt8]] { lock.withLock { writes } }

    /// Quantas dessas escritas pediram confirmação de entrega.
    public var acknowledgedWriteCount: Int { lock.withLock { acknowledgedWrites } }

    public func update(_ change: (inout SimulatedBandContent) -> Void) { lock.withLock { change(&content) } }

    public func dropConnection() {
        lock.withLock { isConnected = false }
        liveTask?.cancel()
        continuation.finish()
    }

    /// Aviso espontâneo de bateria, como a pulseira real envia.
    public func pushBatteryNotice() {
        let (level, charging) = lock.withLock { (content.battery, content.isCharging) }
        emit(QCFrame(command: 0x73, payload: [0x0C, UInt8(level), charging ? 1 : 0]))
    }

    // MARK: PeripheralLink

    public func discoverGATT() async throws -> GATTSnapshot {
        try ensureConnected()
        func characteristic(_ uuid: String, _ properties: CharacteristicProperties) -> GATTSnapshot.Characteristic {
            .init(uuid: GATTUUID(uuid), properties: properties)
        }
        let writable: CharacteristicProperties =
            faults.requiresAcknowledgedWrites ? .write : [.write, .writeWithoutResponse]
        let information = GATTSnapshot.Service(
            uuid: GATTUUID("180A"),
            characteristics: [characteristic("2A26", .read), characteristic("2A27", .read)])
        let command = GATTSnapshot.Service(
            uuid: GATTUUID(QCGATT.commandService),
            characteristics: [
                characteristic(QCGATT.commandWrite, writable),
                characteristic(QCGATT.commandNotify, .notify),
            ])
        let bulk = GATTSnapshot.Service(
            uuid: GATTUUID(QCGATT.bulkService),
            characteristics: [
                characteristic(QCGATT.bulkWrite, writable),
                characteristic(QCGATT.bulkNotify, .notify),
            ])
        switch faults.structure {
        case .family: return GATTSnapshot(services: [information, command, bulk])
        case .commandChannelOnly: return GATTSnapshot(services: [information, command])
        case .unrelated:
            return GATTSnapshot(services: [
                information,
                .init(uuid: GATTUUID("180D"), characteristics: [characteristic("2A37", .notify)]),
            ])
        }
    }

    public func read(_ address: GATTAddress) async throws -> [UInt8] {
        try ensureConnected()
        switch address.characteristic.text {
        case "2A26": return Array("SIMULADA_1.00.00".utf8)
        case "2A27": return Array("SIMULADA_V1.0".utf8)
        default: throw TransportError.characteristicNotFound(address.characteristic)
        }
    }

    public func subscribe(to address: GATTAddress) async throws {
        try ensureConnected()
        if faults.refusesBulkNotifications, address.characteristic == GATTUUID(QCGATT.bulkNotify) {
            throw TransportError.operationFailed("assinatura recusada")
        }
    }

    public func maximumWriteLength() async -> Int { 182 }

    public func write(_ bytes: [UInt8], to address: GATTAddress, withResponse: Bool) async throws {
        try ensureConnected()
        let count = lock.withLock {
            writes.append(bytes)
            if withResponse { acknowledgedWrites += 1 }
            return writes.count
        }
        if let limit = faults.disconnectAfterWrites, count >= limit {
            dropConnection()
            return
        }
        Task {
            if replyDelay > .zero { try? await Task.sleep(for: replyDelay) }
            if address.characteristic == GATTUUID(QCGATT.commandWrite) {
                self.answerCommand(bytes)
            } else {
                self.answerBulk(bytes)
            }
        }
    }

    private func ensureConnected() throws {
        guard lock.withLock({ isConnected }) else { throw TransportError.disconnected }
    }

    // MARK: Respostas

    private func answerCommand(_ bytes: [UInt8]) {
        guard let request = try? QCFrame(validating: bytes) else { return }
        let command = request.command
        if faults.silentCommands.contains(command) { return }
        if faults.unsupportedCommands.contains(command) {
            emit(QCFrame(command: command | QCFrame.errorFlag))
            return
        }
        let content = lock.withLock { self.content }
        var frames: [QCFrame] = []
        switch command {
        case 0x01:
            // Mesmo mapa de recursos observado em uma HK50 real.
            frames = [QCFrame(command: 0x01, payload: [0, 0, 1, 0x12, 0, 0, 0, 0, 1, 0, 0x20, 0, 0, 0x30])]
        case 0x03:
            frames = [QCFrame(command: 0x03, payload: [UInt8(content.battery), content.isCharging ? 1 : 0])]
        case 0x16:
            frames = [QCFrame(command: 0x16, payload: [0x01, 0x01, 10, 5])]
        case 0x2C, 0x36, 0x38:
            frames = [QCFrame(command: command, payload: [0x01, 0x01])]
        case 0x15:
            let seconds = (0..<4).reduce(0) { $0 | Int(request[1 + $1]) << ($1 * 8) }
            let day = LocalDay(daysSinceEpoch: seconds / 86_400)
            frames = Self.heartRateFrames(content.heartRate[day] ?? [:], day: day)
        case 0x37, 0x39:
            let daysAgo = Int(request[1])
            let day = content.today.adding(days: -daysAgo)
            let slots = (command == 0x37 ? content.stress : content.hrv)[day] ?? [:]
            frames = Self.slotFrames(command, slots, daysAgo: faults.usesPlainSlotLayout ? nil : daysAgo)
        case 0x43:
            let day = content.today.adding(days: -Int(request[1]))
            frames = Self.activityFrames(content.activity[day] ?? [], day: day)
        case 0x48:
            let records = content.activity[content.today] ?? []
            func bytes24(_ value: Int) -> [UInt8] {
                [UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
            }
            frames = [
                QCFrame(
                    command: 0x48,
                    payload: bytes24(records.reduce(0) { $0 + $1.steps }) + [0, 0, 0]
                        + bytes24(records.reduce(0) { $0 + $1.centikilocalories } * 10)
                        + bytes24(records.reduce(0) { $0 + $1.meters }) + [0, 0])
            ]
        case 0x50:
            frames = [QCFrame(command: 0x50)]
        case 0x69:
            startLive(kind: request[1])
        case 0x6A:
            liveTask?.cancel()
        default:
            frames = [QCFrame(command: command | QCFrame.errorFlag)]
        }
        let dropped = faults.droppedPackets[command] ?? []
        for (index, frame) in frames.enumerated() where !dropped.contains(index) { emit(frame) }
    }

    private func answerBulk(_ bytes: [UInt8]) {
        guard bytes.count >= QCBulkFrame.headerLength, !faults.silentCommands.contains(bytes[1]) else { return }
        let content = lock.withLock { self.content }
        let reply: QCBulkFrame
        switch bytes[1] {
        case 0x4A:
            lock.withLock { isSessionOpen = true }
            reply = QCBulkFrame(type: 0x4A, body: [0])
        case 0x30:
            reply = QCBulkFrame(type: 0x30, body: [0])
        case 0x2A:
            guard bulkIsAvailable else { return }
            let days = content.oxygen.keys.filter { $0 <= content.today }.sorted()
            reply = QCBulkFrame(
                type: 0x2A,
                body: days.flatMap { day -> [UInt8] in
                    [UInt8(day.days(until: content.today))]
                        + (0..<24).flatMap { hour -> [UInt8] in
                            let pair = content.oxygen[day]?[hour] ?? (0, 0)
                            return [pair.0, pair.1]
                        }
                })
        case 0x27:
            guard bulkIsAvailable else { return }
            var body: [UInt8] = [UInt8(content.nights.count)]
            for night in content.nights {
                let start = UInt16(night.startMinute < 0 ? night.startMinute + 1_440 : night.startMinute)
                let end = UInt16(night.endMinute)
                body += [UInt8(night.daysAgo), UInt8(4 + night.blocks.count * 2)]
                body += [UInt8(start & 0xFF), UInt8(start >> 8), UInt8(end & 0xFF), UInt8(end >> 8)]
                body += night.blocks.flatMap { [$0.code, $0.minutes] }
            }
            // Antes do sono, a pulseira real manda um quadro curto de cochilos.
            emitBulk(QCBulkFrame(type: 0x3E, body: [0]))
            reply = QCBulkFrame(type: 0x27, body: body)
        default:
            return
        }
        emitBulk(reply)
    }

    private var bulkIsAvailable: Bool {
        !faults.bulkRequiresSession || lock.withLock { isSessionOpen }
    }

    private func startLive(kind: UInt8) {
        liveTask?.cancel()
        let onlyIntervals = faults.liveSendsOnlyBeatIntervals
        liveTask = Task {
            var beat = 0
            while !Task.isCancelled {
                // Oscila devagar entre 62 e 74 bpm, como um pulso em repouso.
                let interval = 880 + Int(68 * sin(Double(beat) / 5)) + (beat * 37) % 23
                let frame: QCFrame
                if kind == QCLiveKind.heartRate.rawValue {
                    let bpm = UInt8(60_000 / interval)
                    frame = QCFrame(
                        command: 0x69,
                        payload: [
                            kind, 0, onlyIntervals ? 0 : bpm, 0, 0, UInt8(interval & 0xFF), UInt8(interval >> 8),
                        ])
                } else {
                    frame = QCFrame(command: 0x69, payload: [kind, 0, beat < 3 ? 0 : 97])
                }
                self.emit(frame)
                beat += 1
                try? await Task.sleep(for: self.replyDelay > .zero ? .milliseconds(interval) : .milliseconds(5))
            }
        }
    }

    private func emit(_ frame: QCFrame) {
        var bytes = frame.bytes
        if faults.garbledCommands.contains(frame.command) { bytes[QCFrame.length - 1] ^= 0xFF }
        continuation.yield(IncomingValue(characteristic: GATTUUID(QCGATT.commandNotify), bytes: bytes))
    }

    private func emitBulk(_ frame: QCBulkFrame) {
        let bytes = frame.bytes
        for start in stride(from: 0, to: bytes.count, by: faults.bulkFragmentSize) {
            let chunk = Array(bytes[start..<min(start + faults.bulkFragmentSize, bytes.count)])
            continuation.yield(IncomingValue(characteristic: GATTUUID(QCGATT.bulkNotify), bytes: chunk))
        }
    }

    // MARK: Montagem dos quadros

    static func heartRateFrames(_ slots: [Int: UInt8], day: LocalDay) -> [QCFrame] {
        guard !slots.isEmpty else { return [QCFrame(command: 0x15, payload: [0xFF])] }
        let values = (0..<295).map { slots[$0] ?? 0 }
        let stamp = UInt32(day.daysSinceEpoch * 86_400)
        var frames = [
            QCFrame(command: 0x15, payload: [0, 24, 5]),
            QCFrame(
                command: 0x15,
                payload: [1] + (0..<4).map { UInt8(truncatingIfNeeded: stamp >> ($0 * 8)) } + values[0..<9]),
        ]
        for index in 2..<24 {
            let start = 9 + (index - 2) * 13
            frames.append(QCFrame(command: 0x15, payload: [UInt8(index)] + values[start..<start + 13]))
        }
        return frames
    }

    /// `daysAgo` nulo: formato sem eco do dia, com 13 valores já no primeiro pacote.
    static func slotFrames(_ command: UInt8, _ slots: [Int: UInt8], daysAgo: Int?) -> [QCFrame] {
        guard !slots.isEmpty else { return [QCFrame(command: command, payload: [0xFF])] }
        let values = (0..<52).map { slots[$0] ?? 0 }
        let first = daysAgo.map { [UInt8($0)] + values[0..<12] } ?? Array(values[0..<13])
        var frames = [
            QCFrame(command: command, payload: [0, 5, 30]),
            QCFrame(command: command, payload: [1] + first),
        ]
        for index in 2..<5 {
            let start = (daysAgo == nil ? 13 : 12) + (index - 2) * 13
            frames.append(QCFrame(command: command, payload: [UInt8(index)] + values[start..<start + 13]))
        }
        return frames
    }

    static func activityFrames(
        _ records: [SimulatedBandContent.ActivityRecord], day: LocalDay
    ) -> [QCFrame] {
        guard !records.isEmpty else { return [QCFrame(command: 0x43, payload: [0xFF])] }
        func bcd(_ value: Int) -> UInt8 { UInt8(value / 10 * 16 + value % 10) }
        func pair(_ value: Int) -> [UInt8] {
            let clamped = UInt16(clamping: value)
            return [UInt8(clamped & 0xFF), UInt8(clamped >> 8)]
        }
        return [QCFrame(command: 0x43, payload: [0xF0, UInt8(records.count), 1])]
            + records.enumerated().map { index, record in
                QCFrame(
                    command: 0x43,
                    payload: [
                        bcd(day.year % 100), bcd(day.month), bcd(day.day), UInt8(record.quarter), UInt8(index),
                        UInt8(records.count),
                    ] + pair(record.centikilocalories) + pair(record.steps) + pair(record.meters))
            }
    }
}

/// Rádio simulado com uma lista fixa de pulseiras por perto.
@MainActor
public final class SimulatedCentral: BluetoothCentral {
    public struct Entry {
        public var peripheral: DiscoveredPeripheral
        /// Cria uma ligação nova a cada conexão, como o iOS faz.
        public var makeLink: () -> SimulatedBand

        public init(peripheral: DiscoveredPeripheral, makeLink: @escaping () -> SimulatedBand) {
            self.peripheral = peripheral
            self.makeLink = makeLink
        }
    }

    public private(set) var radioState: RadioState = .unknown
    public let events: AsyncStream<CentralEvent>
    public private(set) var isScanning = false
    /// Última ligação criada para cada pulseira.
    public private(set) var links: [UUID: SimulatedBand] = [:]
    public private(set) var connectionCount = 0
    public var entries: [Entry]
    /// Fora de alcance: `connect` fica esperando, como o Core Bluetooth.
    public var isInRange = true
    /// De quanto em quanto tempo a espera confere se a pulseira voltou.
    public var rangeCheckInterval: Duration = .milliseconds(10)

    private let continuation: AsyncStream<CentralEvent>.Continuation
    private let initialState: RadioState

    public init(entries: [Entry], initialState: RadioState = .poweredOn) {
        self.entries = entries
        self.initialState = initialState
        (events, continuation) = AsyncStream.makeStream()
    }

    deinit { continuation.finish() }

    public func activate() { setRadio(initialState) }

    public func setRadio(_ state: RadioState) {
        radioState = state
        continuation.yield(.radioChanged(state))
        if state != .poweredOn {
            for link in links.values { link.dropConnection() }
            links.removeAll()
        }
    }

    public func startScan() {
        isScanning = true
        for entry in entries where !entry.peripheral.isConnectedToPhone {
            continuation.yield(.discovered(entry.peripheral))
        }
    }

    public func stopScan() { isScanning = false }

    public func peripheralsConnectedToPhone() -> [DiscoveredPeripheral] {
        entries.map(\.peripheral).filter(\.isConnectedToPhone)
    }

    public func connect(to id: UUID) async throws -> any PeripheralLink {
        guard radioState == .poweredOn else { throw TransportError.bluetoothUnavailable }
        guard let entry = entries.first(where: { $0.peripheral.id == id }) else {
            throw TransportError.peripheralNotFound
        }
        while !isInRange {
            try await Task.sleep(for: rangeCheckInterval)
        }
        let link = entry.makeLink()
        links[id] = link
        connectionCount += 1
        return link
    }

    public func disconnect(from id: UUID) {
        links.removeValue(forKey: id)?.dropConnection()
    }

    /// Queda inesperada, provocada pelos testes.
    public func simulateLinkLoss(of id: UUID) {
        guard let link = links.removeValue(forKey: id) else { return }
        link.dropConnection()
        continuation.yield(.disconnected(id, message: "fora de alcance"))
    }
}
