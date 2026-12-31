import BandCore
import BandDemo
import BandProtocol
import Foundation
import Synchronization
import Testing

@testable import BandBluetooth

@Suite("Compatibilidade e teste guiado")
struct DiagnosticTests {
    let context = DiagnosticReport.Context(
        appName: "App", appVersion: "0.1", systemVersion: "iOS", isSimulated: true)

    func run(
        _ faults: SimulatedBandFaults = .init(), content: SimulatedBandContent? = nil,
        change: (inout DiagnosticRunner.Options) -> Void = { _ in }
    ) async throws -> (SimulatedBand, BandSession, DiagnosticReport) {
        let (band, session) = try await openSession(faults, content: content)
        var options = DiagnosticRunner.Options()
        options.liveDuration = .milliseconds(120)
        change(&options)
        let runner = DiagnosticRunner(session: session, clock: fixedClock, options: options)
        let report = await runner.run(
            identity: BandIdentity(peripheralID: band.peripheralID, advertisedName: "Qualquer nome"),
            context: context, onStep: { _ in })
        return (band, session, report)
    }

    func status(_ report: DiagnosticReport, _ kind: DiagnosticStep.Kind) -> DiagnosticStep.Status? {
        report.steps.first { $0.kind == kind }?.status
    }

    @Test("Pulseira da família: tudo decodificado, sem enviar nenhum comando de configuração")
    func fullRun() async throws {
        let (band, _, report) = try await run()
        #expect(report.compatibility.verdict == .compatible)
        for step in report.steps where step.kind != .clock {
            #expect(step.status == .passed, "\(step.kind): \(step.notes)")
        }
        #expect(status(report, .clock) == .skipped)
        let opcodes = Set(band.receivedWrites.map { $0[0] == QCBulkFrame.magic ? $0[1] : $0[0] })
        #expect(opcodes.isDisjoint(with: [0x01, 0x4A, 0x30]))
    }

    @Test("Com autorização, acerta o relógio e lista os recursos declarados")
    func clockWithConsent() async throws {
        let (band, _, report) = try await run { $0.adjustsClock = true }
        #expect(status(report, .clock) == .passed)
        #expect(band.receivedWrites.contains(QCRequest.setClock(fixedNow, timeZone: zone).bytes))
        let notes = try #require(report.steps.first { $0.kind == .clock }).notes
        #expect(notes.last == "Declara: SpO₂, sono detalhado, estresse, HRV")
    }

    @Test("Sessão detalhada só é aberta se a leitura direta falhar e com autorização")
    func detailedSessionOnlyWhenNeeded() async throws {
        func opened(_ band: SimulatedBand) -> Bool {
            band.receivedWrites.contains { $0[0] == QCBulkFrame.magic && $0[1] == 0x4A }
        }
        // Responde direto: a autorização existe, mas não é usada.
        let (direct, _, directReport) = try await run { $0.opensDetailedSession = true }
        #expect(!opened(direct))
        #expect(!directReport.needsDetailedSession)

        var faults = SimulatedBandFaults()
        faults.bulkRequiresSession = true
        let (denied, _, deniedReport) = try await run(faults)
        #expect(!opened(denied))
        #expect(status(deniedReport, .sleep) == .failed)
        #expect(deniedReport.compatibility.verdict == .partiallyCompatible)

        let (allowed, _, allowedReport) = try await run(faults) { $0.opensDetailedSession = true }
        #expect(opened(allowed))
        #expect(allowedReport.needsDetailedSession)
        #expect(status(allowedReport, .oxygenSaturation) == .passed)
        #expect(status(allowedReport, .sleep) == .passed)
        #expect(allowedReport.compatibility.verdict == .compatible)
    }

    @Test("Dispositivo sem os serviços da família é incompatível, mesmo com nome conhecido")
    func unrelated() async throws {
        var faults = SimulatedBandFaults()
        faults.structure = .unrelated
        let (band, _, report) = try await run(faults)
        #expect(report.compatibility.verdict == .incompatible)
        #expect(status(report, .battery) == .unsupported)
        #expect(band.receivedWrites.isEmpty)

        let named = DiscoveredPeripheral(id: UUID(), name: "NOXOR PRO 3", rssi: -40, lastSeen: Date())
        #expect(named.hint == .likely)  // indício para ordenar a lista, nada mais
    }

    @Test("Só o canal de comandos: parcialmente compatível")
    func commandOnly() async throws {
        var faults = SimulatedBandFaults()
        faults.structure = .commandChannelOnly
        let (_, _, report) = try await run(faults)
        #expect(report.compatibility.verdict == .partiallyCompatible)
        #expect(status(report, .sleep) == .unsupported)
        #expect(status(report, .heartRate) == .passed)
    }

    @Test("Serviços certos, mas sem resposta: incompatível")
    func silentBand() async throws {
        var faults = SimulatedBandFaults()
        faults.silentCommands = Set(0...255)
        let (_, _, report) = try await run(faults)
        #expect(report.compatibility.verdict == .incompatible)
        #expect(status(report, .battery) == .failed)
    }

    @Test("Pulseira sem histórico guardado é inconclusiva, não reprovada")
    func emptyBand() async throws {
        let (_, _, report) = try await run(content: SimulatedBandContent(today: today))
        #expect(report.compatibility.verdict == .inconclusive)
        #expect(status(report, .heartRate) == .noData)
        #expect(status(report, .sleep) == .noData)
    }

    @Test("Um histórico não suportado não condena os demais")
    func oneUnsupportedHistory() async throws {
        var faults = SimulatedBandFaults()
        faults.unsupportedCommands = [0x15]
        let (_, _, report) = try await run(faults)
        #expect(status(report, .heartRate) == .unsupported)
        #expect(report.compatibility.result(.history) == .passed)
        #expect(report.compatibility.verdict == .compatible)
    }

    @Test("Queda no meio do teste ainda produz relatório")
    func disconnection() async throws {
        var faults = SimulatedBandFaults()
        faults.disconnectAfterWrites = 6
        let (_, _, report) = try await run(faults)
        #expect(report.steps.count == DiagnosticStep.Kind.allCases.count)
        #expect(status(report, .battery) == .passed)
        #expect(status(report, .sleep) == .skipped)
    }

    @Test("Relatório resumido não leva medições nem o identificador da pulseira")
    func privacy() async throws {
        let (band, session, report) = try await run()
        let safe = report.text(includingHealthData: false, log: session.log)
        let full = report.text(includingHealthData: true, log: session.log)
        let readings = report.steps.flatMap(\.readings)
        #expect(!readings.isEmpty)
        #expect(readings.allSatisfy { !safe.contains($0.value) && full.contains($0.value) })
        for text in [safe, full] {
            #expect(!text.contains(band.peripheralID.uuidString))
            #expect(text.contains("PULSEIRA SIMULADA"))
        }
    }

    @Test("Cada etapa é anunciada ao começar e ao terminar")
    func progress() async throws {
        let (_, session) = try await openSession()
        let seen = Mutex<[DiagnosticStep]>([])
        var options = DiagnosticRunner.Options()
        options.includesLiveHeartRate = false
        _ = await DiagnosticRunner(session: session, clock: fixedClock, options: options).run(
            identity: BandIdentity(peripheralID: UUID()), context: context,
            onStep: { step in seen.withLock { $0.append(step) } })
        let steps = seen.withLock { $0 }
        #expect(steps.filter { $0.status == .running }.count == DiagnosticStep.Kind.allCases.count - 2)
        #expect(Set(steps.map(\.kind)) == Set(DiagnosticStep.Kind.allCases))
    }
}
