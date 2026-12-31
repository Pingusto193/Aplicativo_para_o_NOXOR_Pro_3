import BandCore
import Foundation

/// Canal GATT por onde um pedido trafega.
public enum QCChannel: String, Codable, Hashable, Sendable {
    /// Quadros de 16 bytes.
    case command
    /// Quadros longos 0xBC (SpO₂ e sono).
    case bulk
}

/// O que um comando pode provocar na pulseira. A interface usa isto para pedir consentimento.
public enum CommandSafety: String, Codable, CaseIterable, Sendable {
    /// Apenas consulta. Não muda nada na pulseira.
    case readOnly
    /// Liga um sensor por alguns segundos e desliga em seguida.
    case measurement
    /// Provoca um efeito físico passageiro (vibrar).
    case action
    /// Grava algo na pulseira. Só com autorização explícita da pessoa.
    case configuration

    public var requiresConsent: Bool { self == .configuration }

    public var label: String {
        switch self {
        case .readOnly: "Somente leitura"
        case .measurement: "Medição temporária"
        case .action: "Ação física passageira"
        case .configuration: "Altera a pulseira"
        }
    }
}

/// Medições sob demanda aceitas pelo comando 0x69.
public enum QCLiveKind: UInt8, CaseIterable, Sendable {
    case heartRate = 1
    case oxygenSaturation = 3
    case stress = 8
}

/// Um pedido pronto para envio.
///
/// Não existe inicializador público: só é possível enviar o que está neste arquivo.
/// Redefinição de fábrica, desligamento, reinício, atualização de firmware e transferência
/// de arquivos não têm construtor, e `QCWriteGuard` recusa esses bytes mesmo que apareçam.
public struct QCRequest: Hashable, Sendable {
    /// Nome em português, usado nos registros técnicos.
    public let name: String
    public let channel: QCChannel
    public let opcode: UInt8
    public let bytes: [UInt8]
    public let safety: CommandSafety

    private init(_ name: String, command: UInt8, payload: [UInt8] = [], safety: CommandSafety) {
        self.name = name
        self.channel = .command
        self.opcode = command
        self.bytes = QCFrame(command: command, payload: payload).bytes
        self.safety = safety
    }

    private init(_ name: String, bulk type: UInt8, body: [UInt8], safety: CommandSafety) {
        self.name = name
        self.channel = .bulk
        self.opcode = type
        self.bytes = QCBulkFrame(type: type, body: body).bytes
        self.safety = safety
    }

    // MARK: Somente leitura

    public static let battery = QCRequest("Ler bateria", command: 0x03, safety: .readOnly)

    /// Histórico de um dia civil. A pulseira espera a meia-noite local escrita como se fosse UTC.
    public static func heartRateHistory(day: LocalDay) -> QCRequest {
        let seconds = UInt32(truncatingIfNeeded: day.daysSinceEpoch * 86_400)
        let payload = (0..<4).map { UInt8(truncatingIfNeeded: seconds >> ($0 * 8)) }
        return QCRequest(
            "Histórico de frequência cardíaca", command: 0x15, payload: payload, safety: .readOnly)
    }

    /// `daysAgo`: 0 = hoje, 1 = ontem…
    public static func stressHistory(daysAgo: Int) -> QCRequest {
        QCRequest(
            "Histórico de estresse", command: 0x37, payload: [dayByte(daysAgo)], safety: .readOnly)
    }

    public static func hrvHistory(daysAgo: Int) -> QCRequest {
        QCRequest("Histórico de HRV", command: 0x39, payload: [dayByte(daysAgo)], safety: .readOnly)
    }

    /// Passos, distância e calorias do dia. `0x5F` = 95: até a última das 96 posições de 15 min.
    public static func activityHistory(daysAgo: Int) -> QCRequest {
        QCRequest(
            "Histórico de atividade", command: 0x43,
            payload: [dayByte(daysAgo), 0x0F, 0x00, 0x5F, 0x01], safety: .readOnly)
    }

    public static let todaySummary = QCRequest(
        "Totais de hoje", command: 0x48, safety: .readOnly)

    /// Lê se a medição automática está ligada. Nunca grava: o primeiro byte 0x01 significa "ler".
    public static let heartRateSchedule = QCRequest(
        "Configuração da FC automática", command: 0x16, payload: [0x01], safety: .readOnly)
    public static let oxygenSchedule = QCRequest(
        "Configuração da SpO₂ automática", command: 0x2C, payload: [0x01], safety: .readOnly)
    public static let stressSchedule = QCRequest(
        "Configuração do estresse automático", command: 0x36, payload: [0x01], safety: .readOnly)
    public static let hrvSchedule = QCRequest(
        "Configuração da HRV automática", command: 0x38, payload: [0x01], safety: .readOnly)

    /// SpO₂ de todos os dias guardados.
    public static let oxygenHistory = QCRequest(
        "Histórico de SpO₂", bulk: 0x2A, body: [0xFF], safety: .readOnly)

    /// Todas as noites guardadas.
    public static let sleepHistory = QCRequest(
        "Histórico de sono", bulk: 0x27, body: [0xFF], safety: .readOnly)

    // MARK: Medição sob demanda

    public static func startLive(_ kind: QCLiveKind) -> QCRequest {
        QCRequest(
            "Iniciar medição ao vivo", command: 0x69, payload: [kind.rawValue, 0x01],
            safety: .measurement)
    }

    public static func stopLive(_ kind: QCLiveKind) -> QCRequest {
        QCRequest(
            "Encerrar medição ao vivo", command: 0x6A, payload: [kind.rawValue, 0x00, 0x00],
            safety: .measurement)
    }

    // MARK: Ação física

    /// Faz a pulseira vibrar para ser localizada (confirmado em HK50; em teste na NOXOR).
    public static let findDevice = QCRequest(
        "Localizar pulseira", command: 0x50, payload: [0x55, 0xAA], safety: .action)

    // MARK: Configuração (exige autorização)

    /// Acerta o relógio. A resposta traz o mapa de recursos da pulseira.
    public static func setClock(_ date: Date, timeZone: TimeZone) -> QCRequest {
        let day = LocalDay(date, in: timeZone)
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + timeZone.secondsFromGMT(for: date)
        let second = local - day.daysSinceEpoch * 86_400
        let languageCode: UInt8 = 0x01
        return QCRequest(
            "Acertar relógio", command: 0x01,
            payload: [
                UInt8(bcd: day.year % 100), UInt8(bcd: day.month), UInt8(bcd: day.day),
                UInt8(bcd: second / 3_600), UInt8(bcd: second / 60 % 60), UInt8(bcd: second % 60),
                languageCode,
            ],
            safety: .configuration)
    }

    /// Abertura de sessão no canal longo, exigida por alguns firmwares para liberar sono e SpO₂.
    /// Envia um apelido neutro, nunca a conta real da pessoa.
    public static func openBulkSession(alias: String) -> [QCRequest] {
        var body: [UInt8] = [0x01, 0x01, 0x00, 0xFF, 0xFE]
        for unit in alias.utf16.prefix(32) {
            body.append(UInt8(truncatingIfNeeded: unit))
            body.append(UInt8(truncatingIfNeeded: unit >> 8))
        }
        return [
            QCRequest("Abrir sessão detalhada", bulk: 0x4A, body: body, safety: .configuration),
            QCRequest("Preparar canal detalhado", bulk: 0x30, body: [], safety: .configuration),
        ]
    }

    private static func dayByte(_ daysAgo: Int) -> UInt8 {
        UInt8(clamping: max(0, daysAgo))
    }
}

/// Segunda barreira, aplicada imediatamente antes de cada escrita Bluetooth.
public enum QCWriteGuard {
    public enum Violation: Error, Equatable, Sendable {
        case malformed
        /// Comando fora da lista permitida.
        case notAllowed(channel: QCChannel, opcode: UInt8)
        /// Comando permitido só com um conteúdo específico (ler, vibrar), e veio outro.
        case writeVariantBlocked(opcode: UInt8)
    }

    private static let commandAllowList: Set<UInt8> = [
        0x01, 0x03, 0x15, 0x16, 0x2C, 0x36, 0x37, 0x38, 0x39, 0x43, 0x48, 0x50, 0x69, 0x6A,
    ]
    /// Comandos em que o primeiro byte diz "ler" (0x01) ou "gravar" (0x02).
    private static let readOnlySettings: Set<UInt8> = [0x16, 0x2C, 0x36, 0x38]
    private static let bulkAllowList: Set<UInt8> = [0x27, 0x2A, 0x30, 0x4A]

    public static func validate(_ bytes: [UInt8], channel: QCChannel) throws(Violation) {
        switch channel {
        case .command:
            guard let frame = try? QCFrame(validating: bytes) else { throw .malformed }
            guard commandAllowList.contains(bytes[0]) else {
                throw .notAllowed(channel: .command, opcode: bytes[0])
            }
            let isReadVariant = !readOnlySettings.contains(bytes[0]) || frame[1] == 0x01
            let isKnownAction = bytes[0] != 0x50 || (frame[1] == 0x55 && frame[2] == 0xAA)
            guard isReadVariant, isKnownAction else { throw .writeVariantBlocked(opcode: bytes[0]) }
        case .bulk:
            guard bytes.count >= QCBulkFrame.headerLength, bytes[0] == QCBulkFrame.magic,
                Int(bytes.u16le(at: 2)) == bytes.count - QCBulkFrame.headerLength
            else { throw .malformed }
            guard bulkAllowList.contains(bytes[1]) else {
                throw .notAllowed(channel: .bulk, opcode: bytes[1])
            }
        }
    }
}

/// Identificadores GATT da família.
public enum QCGATT {
    public static let commandService = "6E40FFF0-B5A3-F393-E0A9-E50E24DCCA9E"
    public static let commandWrite = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"
    public static let commandNotify = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"

    public static let bulkService = "DE5BF728-D711-4E47-AF26-65E3012A5DC7"
    public static let bulkWrite = "DE5BF72A-D711-4E47-AF26-65E3012A5DC7"
    public static let bulkNotify = "DE5BF729-D711-4E47-AF26-65E3012A5DC7"

    /// Identificador do protocolo gravado junto com os dados.
    public static let protocolID = "qc-uart"
}
