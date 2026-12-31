import BandAnalytics
import BandCore
import Foundation

/// Marcas do eixo horizontal dos gráficos de evolução, na unidade "dias desde 1970".
public struct AxisTick: Hashable, Sendable, Identifiable {
    public var id: Double { position }
    public let position: Double
    public let label: String

    public init(position: Double, label: String) {
        self.position = position
        self.label = label
    }

    /// Poucas marcas, sempre em datas redondas: dias da semana, semanas ou meses.
    public static func ticks(for range: DayRange, size: BucketSize) -> [AxisTick] {
        switch size {
        case .day where range.count <= 10:
            return range.days.map {
                AxisTick(position: Double($0.daysSinceEpoch), label: String(DateText.shortWeekday($0).dropLast()))
            }
        case .day:
            // De 7 em 7 dias, a partir do mais recente.
            return stride(from: range.count - 1, through: 0, by: -7).reversed().map {
                let day = range.first.adding(days: $0)
                return AxisTick(position: Double(day.daysSinceEpoch), label: "\(day.day)/\(day.month)")
            }
        case .week, .month:
            let starts = range.days.filter { $0.day == 1 }
            // No ano, um mês sim, um não: 12 nomes não cabem na largura do iPhone.
            let step = starts.count > 6 ? 2 : 1
            // O nome é escrito a partir da marca; perto do fim do gráfico ele sairia pela borda.
            let room = range.count / 12
            return starts.enumerated().filter {
                $0.offset % step == 0 && $0.element.days(until: range.last) >= room
            }.map {
                AxisTick(position: Double($0.element.daysSinceEpoch), label: DateText.shortMonth($0.element))
            }
        }
    }
}

/// Marcas do eixo vertical: poucas e redondas na unidade que aparece escrita. Deixar o gráfico escolher
/// produz marcas como 200 minutos, que o rótulo em horas arredondaria para um valor errado.
public enum ValueAxis: Sendable {
    /// 1, 2, 5, 10, 20, 50…
    case number
    /// Minutos, marcados em horas cheias.
    case hours

    private var steps: [Double] {
        switch self {
        case .number: (0...6).flatMap { power in [1, 2, 5].map { $0 * pow(10, Double(power)) } }
        case .hours: [60, 120, 180, 240, 360, 720]
        }
    }

    public func ticks(in range: ClosedRange<Double>, atMost limit: Int = 4) -> [Double] {
        for step in steps {
            let first = Int((range.lowerBound / step).rounded(.up))
            let last = Int((range.upperBound / step).rounded(.down))
            guard first <= last else { continue }
            if last - first < limit { return (first...last).map { Double($0) * step } }
        }
        return []
    }
}

extension SeriesBucket {
    /// Meio do espaço que o ponto ocupa, na mesma unidade de `AxisTick.position`.
    public var position: Double {
        Double(slot.first.daysSinceEpoch + slot.last.daysSinceEpoch) / 2
    }

    /// Média de um único dia ou de vários; muda o texto que acompanha o valor.
    public var isSingleDay: Bool { range.count == 1 }
}

extension Array where Element == SeriesBucket {
    /// Ponto mais próximo do toque.
    public func nearest(to position: Double) -> SeriesBucket? {
        self.min { abs($0.position - position) < abs($1.position - position) }
    }
}
