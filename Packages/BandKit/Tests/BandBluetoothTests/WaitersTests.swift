import Foundation
import Testing

@testable import BandBluetooth

@MainActor
@Suite("Espera por respostas de delegate")
struct WaitersTests {
    struct Failure: Error {}

    @Test("Respostas saem na ordem dos pedidos, por chave")
    func order() async throws {
        let waiters = Waiters<String, Int>()
        let first = Task { try await waiters.wait(for: "a") {} }
        let second = Task { try await waiters.wait(for: "a") {} }
        let other = Task { try await waiters.wait(for: "b") {} }
        try await Task.sleep(for: .milliseconds(20))
        waiters.resolve("b", with: .success(3))
        waiters.resolve("a", with: .success(1))
        waiters.resolve("a", with: .success(2))
        #expect(try await first.value == 1)
        #expect(try await second.value == 2)
        #expect(try await other.value == 3)
        #expect(!waiters.isWaiting(for: "a"))
    }

    @Test("Resposta imediata, dentro do próprio disparo, não se perde")
    func synchronousAnswer() async throws {
        let waiters = Waiters<String, Int>()
        let value = try await waiters.wait(for: "a") { waiters.resolve("a", with: .success(7)) }
        #expect(value == 7)
    }

    @Test("Cancelar libera só quem desistiu")
    func cancellation() async throws {
        let waiters = Waiters<String, Int>()
        let first = Task { try await waiters.wait(for: "a") {} }
        let second = Task { try await waiters.wait(for: "a") {} }
        try await Task.sleep(for: .milliseconds(20))
        first.cancel()
        await #expect(throws: CancellationError.self) { _ = try await first.value }
        waiters.resolve("a", with: .success(5))
        #expect(try await second.value == 5)
    }

    @Test("Queda de conexão encerra todos")
    func failure() async throws {
        let waiters = Waiters<Int, Void>()
        let tasks = (0..<5).map { key in Task { try await waiters.wait(for: key) {} } }
        try await Task.sleep(for: .milliseconds(20))
        waiters.failAll(with: Failure())
        for task in tasks { await #expect(throws: Failure.self) { try await task.value } }
        let hadWaiter = waiters.resolve(0, with: .success(()))
        #expect(!hadWaiter)
    }
}
