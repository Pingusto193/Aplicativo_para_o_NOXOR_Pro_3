import BandCore
import Foundation

/// Resumo de um dia para gráficos de evolução.
public struct DayPoint: Hashable, Sendable, Identifiable {
    public var id: LocalDay { day }
    public let day: LocalDay
    public let average: Double
    public let minimum: Double
    public let maximum: Double

    public init(day: LocalDay, average: Double, minimum: Double, maximum: Double) {
        self.day = day
        self.average = average
        self.minimum = minimum
        self.maximum = maximum
    }

    public init(day: LocalDay, value: Double) {
        self.init(day: day, average: value, minimum: value, maximum: value)
    }
}

/// Dias agrupados em um ponto do gráfico.
public struct SeriesBucket: Hashable, Sendable, Identifiable {
    public var id: LocalDay { range.first }
    /// Dias representados, já cortados nos limites do histórico pedido.
    public let range: DayRange
    /// A semana ou o mês inteiro a que esses dias pertencem: é o espaço que o ponto ocupa no gráfico.
    public let slot: DayRange
    /// Média dos dias com dado. Dias sem dado não contam como zero.
    public let average: Double
    public let minimum: Double
    public let maximum: Double
    public let dayCount: Int
}

public enum BucketSize: String, Hashable, Sendable {
    case day, week, month

    /// Agrupa quando pontos diários ficariam ilegíveis em uma tela de celular.
    public static func suited(to dayCount: Int) -> BucketSize {
        switch dayCount {
        case ...31: .day
        case ...120: .week
        default: .month
        }
    }
}

public enum DaySeries {
    /// Semanas começam na segunda-feira; meses são os do calendário. Períodos sem nenhum dado não
    /// geram ponto: a lacuna fica visível no gráfico.
    public static func buckets(
        _ points: [DayPoint], size: BucketSize, in range: DayRange
    ) -> [SeriesBucket] {
        let grouped = Dictionary(grouping: points.filter { range.contains($0.day) }) {
            period(containing: $0.day, size: size).first
        }
        return grouped.keys.sorted().map { first in
            let days = grouped[first]!
            let slot = period(containing: first, size: size)
            return SeriesBucket(
                range: DayRange(first: max(slot.first, range.first), last: min(slot.last, range.last)),
                slot: slot, average: days.reduce(0) { $0 + $1.average } / Double(days.count),
                minimum: days.map(\.minimum).min()!, maximum: days.map(\.maximum).max()!,
                dayCount: days.count)
        }
    }

    public static func period(containing day: LocalDay, size: BucketSize) -> DayRange {
        switch size {
        case .day:
            return DayRange(first: day, last: day)
        case .week:
            let monday = day.adding(days: -day.weekdayIndex)
            return DayRange(first: monday, last: monday.adding(days: 6))
        case .month:
            let first = LocalDay(year: day.year, month: day.month, day: 1)!
            let nextYear = day.month == 12 ? day.year + 1 : day.year
            let next = LocalDay(year: nextYear, month: day.month % 12 + 1, day: 1)!
            return DayRange(first: first, last: next.adding(days: -1))
        }
    }
}

extension DayRange {
    /// O intervalo estendido até semanas ou meses inteiros. É a largura do gráfico: todas as barras
    /// ocupam o mesmo espaço, mesmo quando a primeira semana ou o mês atual estão pela metade.
    public func extended(to size: BucketSize) -> DayRange {
        DayRange(
            first: DaySeries.period(containing: first, size: size).first,
            last: DaySeries.period(containing: last, size: size).last)
    }
}

/// Comparação entre um período e o imediatamente anterior.
public struct PeriodComparison: Hashable, Sendable {
    public enum Direction: String, Hashable, Sendable { case up, down, stable }

    public let current: Double
    public let previous: Double
    public let direction: Direction

    public var difference: Double { current - previous }
    public var relativeDifference: Double? { previous == 0 ? nil : difference / previous }

    /// Só compara quando os dois períodos têm dados em pelo menos 40% dos dias; com menos do que
    /// isso, a diferença refletiria os dias sem pulseira, e não uma mudança real.
    ///
    /// - Parameter tolerance: variação relativa abaixo da qual os períodos são considerados iguais.
    public init?(current: [Double], previous: [Double], periodDays: Int, tolerance: Double = 0.03) {
        let required = max(1, Int((Double(periodDays) * 0.4).rounded(.up)))
        guard current.count >= required, previous.count >= required,
            let now = Statistics.mean(current), let before = Statistics.mean(previous)
        else { return nil }
        self.current = now
        self.previous = before
        let threshold = abs(before) * tolerance
        direction = abs(now - before) <= threshold ? .stable : now > before ? .up : .down
    }
}
