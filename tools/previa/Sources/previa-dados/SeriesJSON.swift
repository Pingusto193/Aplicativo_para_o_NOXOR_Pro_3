import BandAnalytics
import BandCore
import BandDashboard

/// Evolução por dia, semana ou mês, pronta para desenhar: posições em dias desde 1970 e textos já escritos.
struct SeriesJSON: Encodable {
    struct Bucket: Encodable {
        let position: Double
        let average: Double
        let minimum: Double
        let maximum: Double
        let label: String
        let days: Int
        let isSingleDay: Bool

        init(_ bucket: SeriesBucket) {
            position = bucket.position
            average = bucket.average.compact
            minimum = bucket.minimum.compact
            maximum = bucket.maximum.compact
            label = DateText.range(bucket.range)
            days = bucket.dayCount
            isSingleDay = bucket.isSingleDay
        }
    }

    struct Tick: Encodable {
        let position: Double
        let label: String
    }

    let buckets: [Bucket]
    let ticks: [Tick]
    /// Primeiro e último dia do gráfico, já em semanas ou meses inteiros.
    let first: Int
    let last: Int
    /// Dias pedidos, sem completar semanas ou meses.
    let days: Int
    let size: String

    init(_ buckets: [SeriesBucket], range: DayRange, size: BucketSize) {
        let full = range.extended(to: size)
        self.buckets = buckets.map(Bucket.init)
        ticks = AxisTick.ticks(for: range, size: size).map { Tick(position: $0.position, label: $0.label) }
        first = full.first.daysSinceEpoch
        last = full.last.daysSinceEpoch
        days = range.count
        self.size = size.rawValue
    }
}

struct ComparisonJSON: Encodable {
    let direction: String
    let current: Double
    let previous: Double

    init?(_ comparison: PeriodComparison?) {
        guard let comparison else { return nil }
        direction = comparison.direction.rawValue
        current = comparison.current.compact
        previous = comparison.previous.compact
    }
}

/// Uma medição: minuto do dia, valor e, quando a pulseira informa, os extremos do intervalo.
struct SampleJSON: Encodable {
    let minute: Int
    let value: Double
    let minimum: Double?
    let maximum: Double?
    /// Duração do intervalo, em minutos.
    let length: Double?

    init(_ sample: MetricSample) {
        minute = sample.minuteOfDay
        value = sample.value.compact
        minimum = sample.minimum?.compact
        maximum = sample.maximum?.compact
        length = sample.duration > 0 ? (sample.duration / 60).compact : nil
    }

    /// Em lista, e não em objeto: são centenas por cenário.
    func encode(to encoder: Encoder) throws {
        var list = encoder.unkeyedContainer()
        try list.encode(minute)
        try list.encode(value)
        guard minimum != nil || maximum != nil || length != nil else { return }
        try list.encode(length ?? 0)
        guard let minimum, let maximum else { return }
        try list.encode(minimum)
        try list.encode(maximum)
    }
}
