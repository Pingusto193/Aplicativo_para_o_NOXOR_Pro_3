import Foundation

/// Grandezas escalares registradas ao longo do tempo.
///
/// Passos, distância e calorias ficam em `ActivityInterval`; sono fica em `SleepSession`.
public enum MetricKind: String, Codable, CaseIterable, Sendable {
    case heartRate = "heart_rate"
    case heartRateVariability = "hrv"
    case oxygenSaturation = "spo2"
    case stress

    /// Faixa fisiológica plausível. Fora dela o valor é guardado, mas marcado como suspeito.
    /// São limites de sanidade do sinal, não limites clínicos.
    public var plausibleRange: ClosedRange<Double> {
        switch self {
        case .heartRate: 30...220
        case .heartRateVariability: 1...250
        case .oxygenSaturation: 70...100
        case .stress: 1...100
        }
    }

    public func quality(of value: Double) -> SampleQuality {
        plausibleRange.contains(value) ? .plausible : .outOfRange
    }
}

/// Uma medição (ou o resumo de um intervalo curto) de uma grandeza escalar.
public struct MetricSample: Hashable, Sendable {
    public var metric: MetricKind
    /// Início do intervalo a que a medição se refere.
    public var start: Date
    /// Duração do intervalo. Zero para medições instantâneas.
    public var duration: TimeInterval
    public var value: Double
    /// Extremos dentro do intervalo, quando a pulseira os informa (ex.: SpO₂ por hora).
    public var minimum: Double?
    public var maximum: Double?
    /// Dia civil da medição no fuso em que ela foi feita.
    public var day: LocalDay
    /// Diferença para UTC, em segundos, no momento da medição.
    public var utcOffset: Int
    public var origin: DataOrigin
    public var quality: SampleQuality

    public init(
        metric: MetricKind,
        start: Date,
        duration: TimeInterval = 0,
        value: Double,
        minimum: Double? = nil,
        maximum: Double? = nil,
        day: LocalDay,
        utcOffset: Int,
        origin: DataOrigin,
        quality: SampleQuality? = nil
    ) {
        self.metric = metric
        self.start = start
        self.duration = duration
        self.value = value
        self.minimum = minimum
        self.maximum = maximum
        self.day = day
        self.utcOffset = utcOffset
        self.origin = origin
        self.quality = quality ?? metric.quality(of: value)
    }

    /// Conveniência: calcula dia civil e deslocamento a partir do fuso.
    public init(
        metric: MetricKind,
        start: Date,
        duration: TimeInterval = 0,
        value: Double,
        minimum: Double? = nil,
        maximum: Double? = nil,
        timeZone: TimeZone,
        origin: DataOrigin
    ) {
        self.init(
            metric: metric, start: start, duration: duration, value: value,
            minimum: minimum, maximum: maximum,
            day: LocalDay(start, in: timeZone),
            utcOffset: timeZone.secondsFromGMT(for: start),
            origin: origin
        )
    }

    /// Minutos desde a meia-noite local, útil para eixos de 24 horas.
    public var minuteOfDay: Int {
        let local = Int(start.timeIntervalSince1970) + utcOffset
        return local.flooredRemainder(dividingBy: 86_400) / 60
    }
}

/// Versão enxuta de uma medição, para cálculos sobre períodos longos.
public struct MetricPoint: Hashable, Sendable {
    public let day: LocalDay
    /// Minutos desde a meia-noite local.
    public let minuteOfDay: Int
    public let start: Date
    public let value: Double

    public init(day: LocalDay, minuteOfDay: Int, start: Date, value: Double) {
        self.day = day
        self.minuteOfDay = minuteOfDay
        self.start = start
        self.value = value
    }
}

/// Movimento acumulado em um intervalo curto (15 min ou 1 h, conforme a pulseira).
public struct ActivityInterval: Hashable, Sendable {
    public var start: Date
    public var duration: TimeInterval
    public var steps: Int
    public var distanceMeters: Double
    /// Quilocalorias ativas estimadas pela pulseira.
    public var activeEnergy: Double
    public var day: LocalDay
    public var utcOffset: Int
    public var origin: DataOrigin

    public init(
        start: Date, duration: TimeInterval, steps: Int, distanceMeters: Double,
        activeEnergy: Double, day: LocalDay, utcOffset: Int, origin: DataOrigin
    ) {
        self.start = start
        self.duration = duration
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.activeEnergy = activeEnergy
        self.day = day
        self.utcOffset = utcOffset
        self.origin = origin
    }

    public var minuteOfDay: Int {
        let local = Int(start.timeIntervalSince1970) + utcOffset
        return local.flooredRemainder(dividingBy: 86_400) / 60
    }
}

/// Total do dia informado pela própria pulseira. Pode diferir da soma dos intervalos,
/// porque inclui o intervalo em andamento.
public struct DailyActivityTotal: Hashable, Sendable {
    public var day: LocalDay
    public var steps: Int
    public var distanceMeters: Double
    public var activeEnergy: Double
    public var capturedAt: Date
    public var origin: DataOrigin

    public init(
        day: LocalDay, steps: Int, distanceMeters: Double, activeEnergy: Double,
        capturedAt: Date, origin: DataOrigin
    ) {
        self.day = day
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.activeEnergy = activeEnergy
        self.capturedAt = capturedAt
        self.origin = origin
    }
}

// MARK: - Sono

public enum SleepStage: String, Codable, CaseIterable, Sendable {
    case awake
    case rem
    case light
    case deep

    public var isAsleep: Bool { self != .awake }
}

public struct SleepSegment: Hashable, Sendable {
    public var stage: SleepStage
    public var start: Date
    public var minutes: Int

    public init(stage: SleepStage, start: Date, minutes: Int) {
        self.stage = stage
        self.start = start
        self.minutes = minutes
    }

    public var end: Date { start.addingTimeInterval(TimeInterval(minutes) * 60) }
}

/// Um período de sono. O dia de referência é aquele em que a pessoa acordou.
public struct SleepSession: Hashable, Sendable, Identifiable {
    public var id: String { "\(isNap ? "nap" : "night")-\(day.isoString)-\(Int(start.timeIntervalSince1970))" }
    public var day: LocalDay
    public var start: Date
    public var end: Date
    public var segments: [SleepSegment]
    public var isNap: Bool
    public var utcOffset: Int
    public var origin: DataOrigin

    public init(
        day: LocalDay, start: Date, end: Date, segments: [SleepSegment],
        isNap: Bool = false, utcOffset: Int, origin: DataOrigin
    ) {
        self.day = day
        self.start = start
        self.end = end
        self.segments = segments
        self.isNap = isNap
        self.utcOffset = utcOffset
        self.origin = origin
    }

    public func minutes(in stage: SleepStage) -> Int {
        segments.lazy.filter { $0.stage == stage }.reduce(0) { $0 + $1.minutes }
    }

    /// Tempo efetivamente dormindo (sem os trechos acordado).
    public var asleepMinutes: Int {
        segments.lazy.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.minutes }
    }

    /// Tempo total do período, incluindo trechos acordado.
    public var inBedMinutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }

    /// Fração do período em que a pessoa esteve dormindo.
    public var efficiency: Double? {
        inBedMinutes > 0 ? min(1, Double(asleepMinutes) / Double(inBedMinutes)) : nil
    }

    /// Fração do tempo dormindo passada em `stage` (não se aplica a `.awake`).
    public func share(of stage: SleepStage) -> Double? {
        guard stage.isAsleep, asleepMinutes > 0 else { return nil }
        return Double(minutes(in: stage)) / Double(asleepMinutes)
    }

    /// Quantas vezes houve um trecho acordado entre trechos de sono.
    public var awakenings: Int {
        guard let firstAsleep = segments.firstIndex(where: { $0.stage.isAsleep }),
            let lastAsleep = segments.lastIndex(where: { $0.stage.isAsleep })
        else { return 0 }
        var count = 0
        var wasAwake = false
        for segment in segments[firstAsleep...lastAsleep] {
            if segment.stage == .awake && !wasAwake { count += 1 }
            wasAwake = segment.stage == .awake
        }
        return count
    }

    /// Minutos desde a meia-noite local do dia em que a pessoa acordou.
    /// Negativo quando adormeceu antes da meia-noite.
    public var startMinute: Int { minuteRelativeToWakeDay(start) }
    public var endMinute: Int { minuteRelativeToWakeDay(end) }

    private func minuteRelativeToWakeDay(_ date: Date) -> Int {
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + utcOffset
        return (local - day.daysSinceEpoch * 86_400).flooredDivision(by: 60)
    }
}

// MARK: - Dispositivo

public struct BatteryReading: Hashable, Sendable {
    public var date: Date
    public var level: Int
    public var isCharging: Bool
    public var origin: DataOrigin

    public init(date: Date, level: Int, isCharging: Bool, origin: DataOrigin) {
        self.date = date
        self.level = level
        self.isCharging = isCharging
        self.origin = origin
    }
}

/// O que se sabe sobre a pulseira. Campos ausentes ficam `nil`: o app não supõe valores.
public struct BandIdentity: Hashable, Codable, Sendable {
    /// Identificador que o iOS atribui ao periférico. Não é o endereço MAC e muda por aparelho.
    public var peripheralID: UUID
    public var advertisedName: String?
    public var hardwareRevision: String?
    public var firmwareRevision: String?
    public var softwareRevision: String?
    public var manufacturer: String?
    /// Identificador do protocolo que respondeu corretamente (ex.: "qc-uart").
    public var protocolID: String?

    public init(
        peripheralID: UUID, advertisedName: String? = nil, hardwareRevision: String? = nil,
        firmwareRevision: String? = nil, softwareRevision: String? = nil,
        manufacturer: String? = nil, protocolID: String? = nil
    ) {
        self.peripheralID = peripheralID
        self.advertisedName = advertisedName
        self.hardwareRevision = hardwareRevision
        self.firmwareRevision = firmwareRevision
        self.softwareRevision = softwareRevision
        self.manufacturer = manufacturer
        self.protocolID = protocolID
    }
}

/// Categorias que podem ser lidas de uma pulseira, na ordem em que o app as sincroniza.
public enum DataCategory: String, Codable, CaseIterable, Sendable {
    case battery
    case heartRate = "heart_rate"
    case activity
    case heartRateVariability = "hrv"
    case stress
    case oxygenSaturation = "spo2"
    case sleep

    public var label: String {
        switch self {
        case .battery: "Bateria"
        case .heartRate: "Frequência cardíaca"
        case .activity: "Passos, distância e calorias"
        case .heartRateVariability: "HRV"
        case .stress: "Estresse"
        case .oxygenSaturation: "SpO₂"
        case .sleep: "Sono"
        }
    }
}

/// Resposta da pulseira sobre o que ela diz suportar.
public enum CapabilityState: String, Codable, Sendable {
    case supported
    case unsupported
    /// A pulseira ainda não foi consultada ou não informou.
    case unknown
}
