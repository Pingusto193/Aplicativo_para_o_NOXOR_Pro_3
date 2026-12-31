import BandCore
import Foundation

public struct SyncProgress: Hashable, Sendable {
    public var category: DataCategory?
    public var completed: Int
    public var total: Int

    public init(category: DataCategory? = nil, completed: Int = 0, total: Int = 0) {
        self.category = category
        self.completed = completed
        self.total = total
    }

    public var fraction: Double { total > 0 ? min(1, Double(completed) / Double(total)) : 0 }
}

/// Situação da ligação com a pulseira, como a pessoa deve percebê-la.
public enum BandConnectionState: Hashable, Sendable {
    public enum RadioIssue: String, Hashable, Sendable {
        case poweredOff, unsupported, resetting, starting
    }

    public enum DisconnectReason: Hashable, Sendable {
        /// Nenhuma pulseira escolhida ainda.
        case neverPaired
        case byUser
        /// Caiu, e o iPhone reconecta sozinho quando a pulseira voltar ao alcance.
        case waitingForBand
        case notFound
    }

    case bluetoothUnavailable(RadioIssue)
    case permissionDenied
    case disconnected(DisconnectReason)
    case scanning
    case connecting
    case connected
    case identifyingProtocol
    case syncing(SyncProgress)
    case syncCompleted(Date)
    case incompatible(reason: String)
    case communicationError(message: String)

    public var title: String {
        switch self {
        case .bluetoothUnavailable: "Bluetooth indisponível"
        case .permissionDenied: "Permissão negada"
        case .disconnected: "Desconectado"
        case .scanning: "Buscando dispositivos"
        case .connecting: "Conectando"
        case .connected: "Conectado"
        case .identifyingProtocol: "Identificando protocolo"
        case .syncing: "Sincronizando"
        case .syncCompleted: "Sincronização concluída"
        case .incompatible: "Dispositivo incompatível"
        case .communicationError: "Erro de comunicação"
        }
    }

    public var detail: String {
        switch self {
        case .bluetoothUnavailable(.poweredOff): "Ligue o Bluetooth na Central de Controle."
        case .bluetoothUnavailable(.unsupported): "Este aparelho não tem Bluetooth de baixa energia."
        case .bluetoothUnavailable(.resetting): "O iOS está reiniciando o Bluetooth."
        case .bluetoothUnavailable(.starting): "Aguardando o Bluetooth do iPhone."
        case .permissionDenied: "Autorize o Bluetooth em Ajustes para conectar a pulseira."
        case .disconnected(.neverPaired): "Nenhuma pulseira escolhida."
        case .disconnected(.byUser): "Você desconectou a pulseira."
        case .disconnected(.waitingForBand): "Reconecta sozinha quando a pulseira estiver por perto."
        case .disconnected(.notFound): "Nenhuma pulseira encontrada por perto."
        case .scanning: "Mantenha a pulseira próxima ao iPhone."
        case .connecting: "Estabelecendo a ligação."
        case .connected: "Pronta para sincronizar."
        case .identifyingProtocol: "Conferindo serviços e respostas."
        case .syncing(let progress): progress.category?.label ?? "Preparando"
        case .syncCompleted: "Dados atualizados."
        case .incompatible(let reason): reason
        case .communicationError(let message): message
        }
    }

    public var isBusy: Bool {
        switch self {
        case .scanning, .connecting, .identifyingProtocol, .syncing: true
        default: false
        }
    }
}

/// Regras de transição. Função pura: não fala com o Bluetooth e é testada isoladamente.
/// Eventos que não fazem sentido no estado atual são recusados (retorno `false`).
public struct BandStateMachine: Sendable {
    public enum Event: Hashable, Sendable {
        case radioChanged(RadioState)
        case scanStarted
        case scanEnded(foundAny: Bool)
        case connectionStarted
        case connectionEstablished
        case identificationStarted
        case identificationSucceeded
        case identificationRejected(reason: String)
        case syncStarted(SyncProgress)
        case syncAdvanced(SyncProgress)
        case syncFinished(Date)
        case operationFailed(message: String)
        case linkLost(BandConnectionState.DisconnectReason)
    }

    public private(set) var state: BandConnectionState = .bluetoothUnavailable(.starting)
    /// Há uma conexão de pé (mesmo que a última operação tenha falhado).
    public private(set) var hasLink = false
    /// Motivo a mostrar quando o rádio volta e não há conexão.
    public var restingReason: BandConnectionState.DisconnectReason = .neverPaired

    public init() {}

    @discardableResult
    public mutating func handle(_ event: Event) -> Bool {
        switch (event, state) {
        case (.radioChanged(let radio), _):
            return radioChanged(radio)

        // Sem rádio ou sem permissão, só o próprio rádio muda o estado.
        case (_, .bluetoothUnavailable), (_, .permissionDenied):
            return false

        case (.scanStarted, .disconnected), (.scanStarted, .incompatible),
            (.scanStarted, .communicationError):
            state = .scanning
        case (.scanEnded(let foundAny), .scanning):
            state = .disconnected(foundAny ? restingReason : .notFound)

        case (.connectionStarted, .disconnected), (.connectionStarted, .scanning),
            (.connectionStarted, .incompatible), (.connectionStarted, .communicationError):
            state = .connecting
        case (.connectionEstablished, .connecting):
            hasLink = true
            state = .connected

        case (.identificationStarted, .connected):
            state = .identifyingProtocol
        case (.identificationSucceeded, .identifyingProtocol):
            state = .connected
        case (.identificationRejected(let reason), .identifyingProtocol):
            state = .incompatible(reason: reason)

        case (.syncStarted(let progress), .connected), (.syncStarted(let progress), .syncCompleted):
            state = .syncing(progress)
        case (.syncStarted(let progress), .communicationError) where hasLink:
            state = .syncing(progress)
        case (.syncAdvanced(let progress), .syncing):
            state = .syncing(progress)
        case (.syncFinished(let date), .syncing):
            state = .syncCompleted(date)

        case (.operationFailed(let message), .connecting), (.operationFailed(let message), .connected),
            (.operationFailed(let message), .identifyingProtocol),
            (.operationFailed(let message), .syncing), (.operationFailed(let message), .syncCompleted):
            state = .communicationError(message: message)

        case (.linkLost(let reason), _):
            hasLink = false
            state = .disconnected(reason)

        default:
            return false
        }
        return true
    }

    private mutating func radioChanged(_ radio: RadioState) -> Bool {
        let previous = state
        switch radio {
        case .poweredOn:
            switch state {
            case .bluetoothUnavailable, .permissionDenied: state = .disconnected(restingReason)
            default: break
            }
        case .unauthorized: state = .permissionDenied
        case .poweredOff: state = .bluetoothUnavailable(.poweredOff)
        case .unsupported: state = .bluetoothUnavailable(.unsupported)
        case .resetting: state = .bluetoothUnavailable(.resetting)
        case .unknown: state = .bluetoothUnavailable(.starting)
        }
        if radio != .poweredOn { hasLink = false }
        return state != previous
    }
}
