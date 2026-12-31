import BandCore
import BandProtocol
import Foundation

/// Relógio e fuso do telefone, injetáveis nos testes.
public struct BandClock: Sendable {
    public var now: @Sendable () -> Date
    public var timeZone: @Sendable () -> TimeZone

    public init(
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .autoupdatingCurrent }
    ) {
        self.now = now
        self.timeZone = timeZone
    }

    public static func fixed(_ date: Date, _ timeZone: TimeZone) -> BandClock {
        BandClock(now: { date }, timeZone: { timeZone })
    }

    public var today: LocalDay { LocalDay(now(), in: timeZone()) }

    /// Minuto atual de um dia mostrado na tela. Um dia que já terminou está completo.
    public func currentMinute(of day: LocalDay) -> Int {
        day == today ? LocalDay.minuteOfDay(now(), in: timeZone()) : 1_439
    }
}

/// Dados de uma categoria, já convertidos para o domínio do app.
public struct BandBatch: Sendable, Equatable {
    public var samples: [MetricSample] = []
    public var activity: [ActivityInterval] = []
    public var totals: [DailyActivityTotal] = []
    public var sleep: [SleepSession] = []
    public var battery: BatteryReading?
    /// Falso quando a pulseira parou de responder antes do fim.
    public var isComplete = true
    /// Observações técnicas para o registro (ex.: relógio da pulseira adiantado).
    public var remarks: [String] = []

    public init() {}

    public var recordCount: Int {
        samples.count + activity.count + totals.count + sleep.count + (battery == nil ? 0 : 1)
    }
}

/// O que o restante do app precisa saber sobre uma pulseira, seja qual for o protocolo.
///
/// Para dar suporte a outro dispositivo, crie outra implementação deste protocolo. Sincronização,
/// banco e telas não mudam.
public protocol BandDriver: Sendable {
    var protocolID: String { get }
    /// Quantos dias de histórico a pulseira costuma guardar, contando hoje.
    var historyDepth: Int { get }

    /// Categorias em que a pulseira devolve todos os dias em uma única resposta.
    func deliversAllDaysAtOnce(_ category: DataCategory) -> Bool
    func readBattery(clock: BandClock) async throws -> BatteryReading
    /// Um dia de uma categoria consultada dia a dia.
    func fetch(_ category: DataCategory, day: LocalDay, clock: BandClock) async throws -> BandBatch
    /// Tudo o que a pulseira guarda de uma categoria consultada de uma vez.
    func fetchAll(_ category: DataCategory, clock: BandClock) async throws -> BandBatch
}
