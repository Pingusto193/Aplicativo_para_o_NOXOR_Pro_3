import BandCore
import Foundation
import Testing

@testable import BandBluetooth

@Suite("Máquina de estados da conexão")
struct StateMachineTests {
    func machine(_ events: [BandStateMachine.Event]) -> BandStateMachine {
        var machine = BandStateMachine()
        for event in events { machine.handle(event) }
        return machine
    }

    /// `#expect` não aceita chamadas que modificam o valor; esta função captura o resultado antes.
    func expect(
        _ machine: inout BandStateMachine, _ event: BandStateMachine.Event, accepted: Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let result = machine.handle(event)
        #expect(result == accepted, "\(event)", sourceLocation: sourceLocation)
    }

    let connected: [BandStateMachine.Event] = [
        .radioChanged(.poweredOn), .scanStarted, .connectionStarted, .connectionEstablished,
        .identificationStarted, .identificationSucceeded,
    ]

    @Test("Caminho feliz, da busca à sincronização concluída")
    func happyPath() {
        var machine = BandStateMachine()
        let done = Date(timeIntervalSince1970: 1_000)
        let steps: [(BandStateMachine.Event, BandConnectionState)] = [
            (.radioChanged(.poweredOn), .disconnected(.neverPaired)),
            (.scanStarted, .scanning),
            (.connectionStarted, .connecting),
            (.connectionEstablished, .connected),
            (.identificationStarted, .identifyingProtocol),
            (.identificationSucceeded, .connected),
            (.syncStarted(SyncProgress(completed: 0, total: 3)), .syncing(SyncProgress(completed: 0, total: 3))),
            (.syncAdvanced(SyncProgress(completed: 2, total: 3)), .syncing(SyncProgress(completed: 2, total: 3))),
            (.syncFinished(done), .syncCompleted(done)),
        ]
        for (event, expected) in steps {
            expect(&machine, event, accepted: true)
            #expect(machine.state == expected)
        }
        #expect(machine.hasLink)
    }

    @Test("Sem rádio ou sem permissão nada acontece até o rádio voltar")
    func radioGate() {
        var machine = BandStateMachine()
        expect(&machine, .scanStarted, accepted: false)
        machine.handle(.radioChanged(.unauthorized))
        #expect(machine.state == .permissionDenied)
        expect(&machine, .connectionStarted, accepted: false)
        expect(&machine, .linkLost(.waitingForBand), accepted: false)
        machine.handle(.radioChanged(.poweredOff))
        #expect(machine.state == .bluetoothUnavailable(.poweredOff))
        machine.handle(.radioChanged(.poweredOn))
        #expect(machine.state == .disconnected(.neverPaired))
    }

    @Test("Desligar o Bluetooth durante a sincronização interrompe tudo")
    func powerOffWhileSyncing() {
        var machine = machine(connected + [.syncStarted(SyncProgress())])
        machine.handle(.radioChanged(.poweredOff))
        #expect(machine.state == .bluetoothUnavailable(.poweredOff))
        #expect(!machine.hasLink)
    }

    @Test("Progresso atrasado não ressuscita uma sincronização encerrada")
    func lateProgress() {
        let done = Date(timeIntervalSince1970: 1_000)
        var machine = machine(connected + [.syncStarted(SyncProgress()), .syncFinished(done)])
        expect(&machine, .syncAdvanced(SyncProgress(completed: 1, total: 2)), accepted: false)
        #expect(machine.state == .syncCompleted(done))
    }

    @Test("Depois de um erro com a conexão de pé, dá para sincronizar de novo")
    func retryAfterError() {
        var machine = machine(connected + [.syncStarted(SyncProgress()), .operationFailed(message: "x")])
        #expect(machine.state == .communicationError(message: "x"))
        expect(&machine, .syncStarted(SyncProgress()), accepted: true)
    }

    @Test("Sem conexão, um erro não permite sincronizar")
    func noSyncWithoutLink() {
        var machine = machine([
            .radioChanged(.poweredOn), .connectionStarted, .operationFailed(message: "x"),
        ])
        expect(&machine, .syncStarted(SyncProgress()), accepted: false)
        expect(&machine, .connectionStarted, accepted: true)
    }

    @Test("Busca vazia informa que nada foi encontrado")
    func emptyScan() {
        let machine = machine([.radioChanged(.poweredOn), .scanStarted, .scanEnded(foundAny: false)])
        #expect(machine.state == .disconnected(.notFound))
    }

    @Test("Todos os estados têm título e explicação em português")
    func texts() {
        let states: [BandConnectionState] = [
            .bluetoothUnavailable(.poweredOff), .permissionDenied, .disconnected(.byUser), .scanning,
            .connecting, .connected, .identifyingProtocol, .syncing(SyncProgress(category: .sleep)),
            .syncCompleted(Date()), .incompatible(reason: "motivo"), .communicationError(message: "erro"),
        ]
        #expect(Set(states.map(\.title)).count == states.count)
        #expect(states.allSatisfy { !$0.detail.isEmpty })
    }
}
