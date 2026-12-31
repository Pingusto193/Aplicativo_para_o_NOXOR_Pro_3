/// Transforma respostas entregues por delegate em chamadas `async`.
///
/// Cada chave (por exemplo, uma característica) tem a sua fila. Quem espera pode ser cancelado, e
/// uma queda de conexão encerra todos de uma vez, sem deixar tarefa pendurada.
@MainActor
final class Waiters<Key: Hashable & Sendable, Value: Sendable> {
    private struct Entry {
        let token: Int
        let continuation: CheckedContinuation<Value, any Error>
    }

    private var entries: [Key: [Entry]] = [:]
    private var lastToken = 0

    init() {}

    func isWaiting(for key: Key) -> Bool { entries[key]?.isEmpty == false }

    /// Registra a espera e só então dispara `start`, para a resposta nunca chegar antes.
    func wait(for key: Key, start: () -> Void) async throws -> Value {
        lastToken += 1
        let token = lastToken
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                entries[key, default: []].append(Entry(token: token, continuation: continuation))
                start()
            }
        } onCancel: {
            Task { @MainActor in self.cancel(key, token: token) }
        }
    }

    /// Entrega o resultado a quem está esperando há mais tempo. Devolve se havia alguém.
    @discardableResult
    func resolve(_ key: Key, with result: Result<Value, any Error>) -> Bool {
        guard var queue = entries[key], !queue.isEmpty else { return false }
        let entry = queue.removeFirst()
        entries[key] = queue.isEmpty ? nil : queue
        entry.continuation.resume(with: result)
        return true
    }

    func failAll(with error: any Error) {
        let pending = entries.values.joined()
        entries.removeAll()
        for entry in pending { entry.continuation.resume(throwing: error) }
    }

    private func cancel(_ key: Key, token: Int) {
        guard let index = entries[key]?.firstIndex(where: { $0.token == token }) else { return }
        let entry = entries[key]!.remove(at: index)
        if entries[key]!.isEmpty { entries[key] = nil }
        entry.continuation.resume(throwing: CancellationError())
    }
}
