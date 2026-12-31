import BandCore
import BandProtocol
import Foundation

public enum BandSessionError: Error, Equatable, Sendable {
    /// A conexão caiu.
    case disconnected
    /// A pulseira não respondeu a tempo.
    case timeout(request: String)
    /// A pulseira respondeu que não conhece o comando.
    case unsupported(request: String)
    /// O periférico não tem o canal necessário para este pedido.
    case channelMissing(QCChannel)
    /// A trava de segurança recusou o envio.
    case blocked(request: String)
    case transport(String)

    public var message: String {
        switch self {
        case .disconnected: "A conexão com a pulseira caiu."
        case .timeout(let request): "A pulseira não respondeu a “\(request)”."
        case .unsupported(let request): "A pulseira não reconhece “\(request)”."
        case .channelMissing(.command): "O dispositivo não tem o canal de comandos esperado."
        case .channelMissing(.bulk): "O dispositivo não tem o canal de dados detalhados."
        case .blocked(let request): "Envio bloqueado pela trava de segurança: “\(request)”."
        case .transport(let detail): "Falha no Bluetooth: \(detail)"
        }
    }
}

/// Conversa com uma pulseira conectada: um pedido por vez, em fila, com prazo, remontagem de
/// respostas em várias partes e registro técnico.
///
/// Não conhece telas, banco de dados nem Core Bluetooth.
public actor BandSession {
    public struct Timing: Sendable {
        /// Limite de uma conexão pedida pela pessoa. As automáticas esperam sem prazo.
        public var connection: Duration = .seconds(20)
        /// Descoberta, assinatura, leitura e escrita GATT.
        public var gattOperation: Duration = .seconds(10)
        /// Espera pela primeira parte de uma resposta.
        public var firstReply: Duration = .seconds(4)
        /// Silêncio, depois da última parte, que encerra uma resposta incompleta.
        public var silence: Duration = .milliseconds(1_500)
        /// O canal detalhado demora mais: a pulseira monta o quadro inteiro antes de enviar.
        public var bulkReply: Duration = .seconds(12)
        /// Pausa depois de um prazo estourado, para uma resposta atrasada não contaminar a próxima.
        public var settleAfterTimeout: Duration = .milliseconds(400)
        /// Reenvio do pedido de medição ao vivo quando a pulseira se cala.
        public var liveSilence: Duration = .seconds(6)
        public var liveTick: Duration = .seconds(1)

        public init() {}

        public static let standard = Timing()

        /// Prazos curtos para os testes automatizados, mas não curtos demais: em uma máquina ocupada, uma
        /// resposta que já chegou ainda espera a vez de ser entregue.
        public static let testing: Timing = {
            var timing = Timing()
            timing.connection = .seconds(1)
            timing.gattOperation = .seconds(2)
            timing.firstReply = .milliseconds(400)
            timing.silence = .milliseconds(300)
            timing.bulkReply = .milliseconds(500)
            timing.settleAfterTimeout = .milliseconds(5)
            timing.liveSilence = .milliseconds(80)
            timing.liveTick = .milliseconds(10)
            return timing
        }()
    }

    public nonisolated let peripheralID: UUID
    /// Avisos espontâneos da pulseira. Um único consumidor.
    public nonisolated let notices: AsyncStream<QCNotice>
    public nonisolated let log: BandLog

    private let link: any PeripheralLink
    private let timing: Timing
    private let noticeContinuation: AsyncStream<QCNotice>.Continuation

    private(set) var snapshot: GATTSnapshot?
    private var subscriptions: Set<GATTAddress> = []
    private var isOpen = true
    private var pump: Task<Void, Never>?
    private var assembler = QCBulkAssembler()

    public init(link: any PeripheralLink, timing: Timing = .standard, log: BandLog) {
        self.link = link
        self.timing = timing
        self.log = log
        self.peripheralID = link.peripheralID
        (notices, noticeContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(32))
    }

    // MARK: Preparação

    static let commandWrite = GATTAddress(QCGATT.commandService, QCGATT.commandWrite)
    static let commandNotify = GATTAddress(QCGATT.commandService, QCGATT.commandNotify)
    static let bulkWrite = GATTAddress(QCGATT.bulkService, QCGATT.bulkWrite)
    static let bulkNotify = GATTAddress(QCGATT.bulkService, QCGATT.bulkNotify)

    /// Descobre os serviços e assina as notificações dos canais que existirem.
    public func prepare() async throws -> GATTSnapshot {
        log.record(.info, "Descobrindo serviços")
        let link = link
        let snapshot = try await gatt { try await link.discoverGATT() }
        self.snapshot = snapshot
        log.record(.info, "\(snapshot.services.count) serviços encontrados")
        startPump()

        for address in [Self.commandNotify, Self.bulkNotify] {
            guard let properties = snapshot.properties(of: address) else { continue }
            guard properties.contains(.notify) || properties.contains(.indicate) else {
                log.record(.warning, "\(address.characteristic) existe, mas não notifica")
                continue
            }
            let name = address.characteristic.knownName ?? address.characteristic.text
            do {
                try await gatt { try await link.subscribe(to: address) }
                subscriptions.insert(address)
                log.record(.info, "Notificações ativas em \(name)")
            } catch let error as BandSessionError where address == Self.bulkNotify && error != .disconnected {
                // Sem o canal detalhado ainda dá para ler bateria, FC e passos.
                log.record(.warning, "Sem notificações em \(name): \(error.message)")
            }
        }
        return snapshot
    }

    public func hasChannel(_ channel: QCChannel) -> Bool {
        switch channel {
        case .command: has(Self.commandWrite) && subscriptions.contains(Self.commandNotify)
        case .bulk: has(Self.bulkWrite) && subscriptions.contains(Self.bulkNotify)
        }
    }

    private func has(_ address: GATTAddress) -> Bool { snapshot?.properties(of: address) != nil }

    /// Lê uma característica de texto do serviço padrão de informações. `nil` se não existir.
    public func deviceInformation(_ characteristic: String) async -> String? {
        let address = GATTAddress("180A", characteristic)
        guard snapshot?.properties(of: address)?.contains(.read) == true else { return nil }
        let link = link
        do {
            let bytes = try await gatt { try await link.read(address) }
            let text = String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            log.record(.info, "\(address.characteristic.knownName ?? characteristic): \(text.isEmpty ? "(vazio)" : text)")
            return text.isEmpty ? nil : text
        } catch {
            log.record(.warning, "Não foi possível ler \(address.characteristic.knownName ?? characteristic)")
            return nil
        }
    }

    public func close() {
        guard isOpen else { return }
        linkClosed()
        pump?.cancel()
    }

    // MARK: Pedido e resposta

    /// Envia um pedido e espera a resposta completa.
    ///
    /// Se a resposta parar no meio, devolve o que chegou quando o coletor permitir (marcado como
    /// incompleto); se nada chegar, lança `timeout`.
    public func perform<C: ResponseCollector>(
        _ request: QCRequest, collecting collector: C
    ) async throws -> C.Output {
        try await acquire()
        defer { release() }
        try Task.checkCancellation()
        guard isOpen else { throw BandSessionError.disconnected }
        guard hasChannel(request.channel) else { throw BandSessionError.channelMissing(request.channel) }

        let id = makeID()
        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation {
                    (continuation: CheckedContinuation<C.Output, any Error>) in
                    begin(id: id, request: request, collector: collector, continuation: continuation)
                }
            } onCancel: {
                Task { await self.abandon(id, with: CancellationError()) }
            }
        } catch let error as BandSessionError {
            log.record(.failure, error.message)
            if case .timeout = error { try? await Task.sleep(for: timing.settleAfterTimeout) }
            throw error
        }
    }

    /// Envia sem esperar resposta (ex.: encerrar medição, vibrar).
    public func send(_ request: QCRequest) async throws {
        try await acquire()
        defer { release() }
        guard isOpen else { throw BandSessionError.disconnected }
        try await write(request)
    }

    /// Abertura de sessão no canal detalhado, exigida por alguns firmwares. Envia um apelido
    /// neutro. Devolve se a pulseira confirmou; o silêncio não impede a tentativa de leitura.
    @discardableResult
    public func openDetailedSession() async -> Bool {
        var confirmed = false
        for request in QCRequest.openBulkSession(alias: "app") {
            let answer = try? await perform(request, collecting: BulkCollector.acknowledgement(type: request.opcode))
            confirmed = confirmed || answer == true
        }
        return confirmed
    }

    private struct Transaction {
        let id: Int
        let request: QCRequest
        /// Devolve `nil` se a mensagem não pertence ao pedido; `true` quando ele terminou.
        let offer: (QCMessage) -> Bool?
        /// Encerra com o que já chegou ou, se nada for aproveitável, com o erro indicado.
        let expire: (any Error) -> Void
        let fail: (any Error) -> Void
    }

    private var transaction: Transaction?
    private var timer: Task<Void, Never>?

    private func begin<C: ResponseCollector>(
        id: Int, request: QCRequest, collector initial: C,
        continuation: CheckedContinuation<C.Output, any Error>
    ) {
        var collector = initial
        transaction = Transaction(
            id: id, request: request,
            offer: { message in
                switch collector.consume(message) {
                case .ignored: return nil
                case .pending: return false
                case .finished(let output):
                    continuation.resume(returning: output)
                    return true
                case .unsupported:
                    continuation.resume(throwing: BandSessionError.unsupported(request: request.name))
                    return true
                }
            },
            expire: { error in
                if let partial = collector.partialOutput() {
                    continuation.resume(returning: partial)
                } else {
                    continuation.resume(throwing: error)
                }
            },
            fail: { continuation.resume(throwing: $0) })

        startTimer(id, after: request.channel == .bulk ? timing.bulkReply : timing.firstReply)
        Task {
            do {
                try await self.write(request)
            } catch {
                self.abandon(id, with: error)
            }
        }
    }

    private func startTimer(_ id: Int, after duration: Duration) {
        timer?.cancel()
        timer = Task {
            guard (try? await Task.sleep(for: duration)) != nil else { return }
            self.expire(id)
        }
    }

    private func expire(_ id: Int) {
        guard let current = transaction, current.id == id else { return }
        finishTransaction()
        log.record(.warning, "Fim da espera por “\(current.request.name)”")
        current.expire(BandSessionError.timeout(request: current.request.name))
    }

    private func abandon(_ id: Int, with error: any Error) {
        guard let current = transaction, current.id == id else { return }
        finishTransaction()
        current.fail(error)
    }

    private func finishTransaction() {
        transaction = nil
        timer?.cancel()
        timer = nil
    }

    // MARK: Medição ao vivo

    /// Liga um sensor e entrega as leituras até o limite, o cancelamento ou a desconexão.
    /// Ocupa a fila enquanto dura e sempre manda a pulseira parar no final.
    public nonisolated func live(
        _ kind: QCLiveKind, limit: Duration
    ) -> AsyncThrowingStream<QCLiveReading, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(64)) { continuation in
            let task = Task {
                do {
                    try await self.runLive(kind, limit: limit, continuation: continuation)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private var liveKind: QCLiveKind?
    private var liveContinuation: AsyncThrowingStream<QCLiveReading, any Error>.Continuation?
    private var lastLiveReading = ContinuousClock.now

    private func runLive(
        _ kind: QCLiveKind, limit: Duration,
        continuation: AsyncThrowingStream<QCLiveReading, any Error>.Continuation
    ) async throws {
        try await acquire()
        defer { release() }
        guard isOpen else { throw BandSessionError.disconnected }
        guard hasChannel(.command) else { throw BandSessionError.channelMissing(.command) }

        liveKind = kind
        liveContinuation = continuation
        lastLiveReading = .now
        let deadline = ContinuousClock.now + limit
        var retries = 0
        var failure: (any Error)?
        do {
            try await write(.startLive(kind))
            while isOpen, ContinuousClock.now < deadline {
                try await Task.sleep(for: timing.liveTick)
                if ContinuousClock.now - lastLiveReading > timing.liveSilence {
                    guard retries < 3 else {
                        throw BandSessionError.timeout(request: QCRequest.startLive(kind).name)
                    }
                    retries += 1
                    lastLiveReading = .now
                    try await write(.startLive(kind))
                }
            }
        } catch {
            failure = error
        }
        liveKind = nil
        liveContinuation = nil
        if isOpen {
            // Em uma tarefa à parte: mesmo que a medição tenha sido cancelada, o sensor
            // precisa receber a ordem de desligar.
            await Task { try? await self.write(.stopLive(kind)) }.value
        } else if failure == nil {
            failure = BandSessionError.disconnected
        }
        if let failure { throw failure }
    }

    // MARK: Escrita e leitura

    private func write(_ request: QCRequest) async throws {
        do {
            try QCWriteGuard.validate(request.bytes, channel: request.channel)
        } catch {
            throw BandSessionError.blocked(request: request.name)
        }
        let address = request.channel == .command ? Self.commandWrite : Self.bulkWrite
        guard let properties = snapshot?.properties(of: address) else {
            throw BandSessionError.channelMissing(request.channel)
        }
        // Sem confirmação, como todos os projetos que comprovadamente falam com esta família. Com
        // confirmação é o plano B, para um firmware que só aceite assim.
        let withResponse = !properties.contains(.writeWithoutResponse)
        let link = link
        let limit = max(20, await link.maximumWriteLength())
        log.record(.sent, request.name, bytes: request.bytes)
        for start in stride(from: 0, to: request.bytes.count, by: limit) {
            let chunk = Array(request.bytes[start..<min(start + limit, request.bytes.count)])
            try await gatt { try await link.write(chunk, to: address, withResponse: withResponse) }
        }
    }

    private func gatt<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        do {
            return try await withDeadline(timing.gattOperation, operation)
        } catch is DeadlineExceeded {
            throw BandSessionError.transport("o iPhone não concluiu a operação a tempo")
        } catch let error as TransportError {
            switch error {
            case .disconnected: throw BandSessionError.disconnected
            case .operationFailed(let detail), .connectionFailed(let detail):
                throw BandSessionError.transport(detail)
            case .characteristicNotFound(let uuid):
                throw BandSessionError.transport("característica \(uuid) ausente")
            case .bluetoothUnavailable, .peripheralNotFound:
                throw BandSessionError.disconnected
            }
        }
    }

    private func startPump() {
        guard pump == nil else { return }
        let incoming = link.incoming
        pump = Task {
            for await value in incoming { self.receive(value) }
            self.linkClosed()
        }
    }

    private func receive(_ value: IncomingValue) {
        if value.characteristic == Self.commandNotify.characteristic {
            guard value.bytes.count.isMultiple(of: QCFrame.length), !value.bytes.isEmpty else {
                recordUnverified("Resposta com tamanho inesperado", value.bytes)
                return
            }
            for start in stride(from: 0, to: value.bytes.count, by: QCFrame.length) {
                let bytes = Array(value.bytes[start..<start + QCFrame.length])
                do {
                    dispatch(.command(try QCFrame(validating: bytes)), raw: bytes)
                } catch {
                    recordUnverified("Quadro com verificação incorreta", bytes)
                }
            }
        } else if value.characteristic == Self.bulkNotify.characteristic {
            for event in assembler.append(value.bytes) {
                switch event {
                case .frame(let frame): dispatch(.bulk(frame), raw: frame.bytes)
                case .corrupted(let type, _, _):
                    log.record(.warning, "Quadro longo \(HexText.string([type])) corrompido, descartado")
                case .skipped(let count):
                    log.record(.warning, "\(count) bytes fora de quadro ignorados")
                }
            }
            if assembler.pendingByteCount > 0, let transaction, transaction.request.channel == .bulk {
                // Ainda chegando: renova o prazo enquanto houver progresso.
                startTimer(transaction.id, after: timing.bulkReply)
            }
        }
    }

    private func recordReceived(_ text: String, _ bytes: [UInt8], on channel: QCChannel) {
        log.record(
            .received, text, bytes: bytes,
            healthDataStart: QCRedaction.firstHealthByte(in: bytes, channel: channel))
    }

    private func recordUnverified(_ text: String, _ bytes: [UInt8]) {
        log.record(.warning, text, bytes: bytes, healthDataStart: QCRedaction.unverifiedPrefix)
    }

    private func dispatch(_ message: QCMessage, raw: [UInt8]) {
        let channel: QCChannel = if case .bulk = message { .bulk } else { .command }
        if case .command(let frame) = message {
            if let notice = QCNotice(frame) {
                recordReceived("Aviso da pulseira", raw, on: .command)
                noticeContinuation.yield(notice)
                return
            }
            if let kind = liveKind, let reading = QCLiveReading(frame), reading.kind == kind {
                recordReceived("Leitura ao vivo", raw, on: .command)
                lastLiveReading = .now
                liveContinuation?.yield(reading)
                return
            }
        }
        guard let current = transaction, let isFinished = current.offer(message) else {
            recordReceived("Mensagem não solicitada", raw, on: channel)
            return
        }
        recordReceived(current.request.name, raw, on: channel)
        if isFinished {
            finishTransaction()
        } else {
            startTimer(current.id, after: timing.silence)
        }
    }

    private func linkClosed() {
        guard isOpen else { return }
        isOpen = false
        log.record(.info, "Conexão encerrada")
        if let current = transaction {
            finishTransaction()
            current.fail(BandSessionError.disconnected)
        }
        for waiter in waiters { waiter.continuation.resume(throwing: BandSessionError.disconnected) }
        waiters.removeAll()
        noticeContinuation.finish()
    }

    // MARK: Fila

    private struct Waiter {
        let id: Int
        let continuation: CheckedContinuation<Void, any Error>
    }

    private var isBusy = false
    private var waiters: [Waiter] = []
    private var lastID = 0

    private func makeID() -> Int {
        lastID += 1
        return lastID
    }

    private func acquire() async throws {
        guard isOpen else { throw BandSessionError.disconnected }
        guard isBusy else {
            isBusy = true
            return
        }
        let id = makeID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiters.append(Waiter(id: id, continuation: $0)) }
        } onCancel: {
            Task { await self.cancelWaiter(id) }
        }
    }

    private func release() {
        if waiters.isEmpty {
            isBusy = false
        } else {
            // A vez passa direto para o próximo; `isBusy` continua verdadeiro.
            waiters.removeFirst().continuation.resume()
        }
    }

    private func cancelWaiter(_ id: Int) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }
}
