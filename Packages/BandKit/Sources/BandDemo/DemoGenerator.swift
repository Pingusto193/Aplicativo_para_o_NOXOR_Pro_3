import BandCore
import Foundation

/// Conjunto fictício completo. Tudo leva a procedência `.demo`.
public struct DemoDataset: Sendable {
    public var samples: [MetricSample] = []
    public var activity: [ActivityInterval] = []
    public var sleep: [SleepSession] = []

    public init() {}
}

/// Cria um histórico fictício, porém coerente: a frequência cardíaca cai durante o sono, sobe com
/// os passos e com o treino; HRV e estresse acompanham a qualidade da noite.
public struct DemoGenerator: Sendable {
    private let scenario: DemoScenario
    private let now: Date
    private let timeZone: TimeZone
    private let seed: UInt64

    public init(scenario: DemoScenario, now: Date, timeZone: TimeZone, seed: UInt64 = 2026) {
        self.scenario = scenario
        self.now = now
        self.timeZone = timeZone
        self.seed = seed
    }

    /// Momento até o qual existem dados fictícios.
    public var dataEnd: Date {
        guard scenario == .bandDisconnected else { return now }
        let yesterday = LocalDay(now, in: timeZone).adding(days: -1)
        return min(now, yesterday.date(minutesFromMidnight: 18 * 60 + 20, in: timeZone))
    }

    // MARK: Perfil de cada dia

    struct Workout {
        let start: Int
        let duration: Int
        let peakHeartRate: Double
        let isRun: Bool
    }

    struct Profile {
        let day: LocalDay
        /// Minutos relativos à meia-noite do dia em que acorda.
        let sleepStart: Int
        let sleepEnd: Int
        let blocks: [(stage: SleepStage, minutes: Int)]
        let restingHeartRate: Double
        let hrv: Double
        let stress: Double
        let stepTarget: Double
        let workout: Workout?
    }

    func profile(for day: LocalDay, today: LocalDay) -> Profile {
        var random = SeededGenerator(seed: seed ^ (UInt64(day.key) &* 0x9E37_79B9))
        let daysAgo = day.days(until: today)
        let isWeekend = day.weekdayIndex >= 5

        // Condicionamento melhora devagar ao longo do histórico.
        let fitness = max(0, 1 - Double(daysAgo) / 400)
        var restingHeartRate = random.normal(mean: 59 - 5 * fitness, deviation: 1.3)
        var hrv = random.normal(mean: 44 + 12 * fitness, deviation: 5)
        var stress = random.normal(mean: 38, deviation: 5)
        var start = Int(random.normal(mean: isWeekend ? 25 : -28, deviation: 26))
        var duration = Int(random.normal(mean: isWeekend ? 474 : 434, deviation: 34))
        var fragmentation = random.uniform(0.6...1.3)
        var depth = random.uniform(0.85...1.15)
        var steps = random.normal(mean: isWeekend ? 7_200 : 8_900, deviation: 1_500)

        var workout: Workout?
        if [0, 2, 4].contains(day.weekdayIndex), random.chance(0.85) {
            workout = Workout(
                start: 18 * 60 + random.integer(0...45), duration: random.integer(48...65),
                peakHeartRate: random.uniform(128...142), isRun: false)
        } else if day.weekdayIndex == 5, random.chance(0.7) {
            workout = Workout(
                start: 8 * 60 + random.integer(0...60), duration: random.integer(35...50),
                peakHeartRate: random.uniform(150...163), isRun: true)
        }

        switch scenario {
        case .poorSleep where daysAgo == 0:
            start = 74
            duration = 286
            fragmentation = 3.4
            depth = 0.55
            hrv *= 0.72
            restingHeartRate += 6
            stress += 17
        case .goodRecovery where daysAgo <= 1:
            start = -72
            duration = 492
            fragmentation = 0.4
            depth = 1.25
            hrv *= 1.2
            restingHeartRate -= 3.5
            stress -= 10
        case .lowActivity where daysAgo <= 2:
            steps = random.uniform(1_300...2_100)
            workout = nil
        default:
            break
        }

        let blocks = Self.sleepBlocks(
            duration: duration, fragmentation: fragmentation, depth: depth, random: &random)
        return Profile(
            day: day, sleepStart: start, sleepEnd: start + blocks.reduce(0) { $0 + $1.minutes },
            blocks: blocks, restingHeartRate: restingHeartRate, hrv: max(18, hrv),
            stress: min(80, max(12, stress)), stepTarget: max(900, steps), workout: workout)
    }

    /// Ciclos de cerca de 90 minutos: sono profundo concentrado no início, REM no fim.
    static func sleepBlocks(
        duration: Int, fragmentation: Double, depth: Double, random: inout SeededGenerator
    ) -> [(stage: SleepStage, minutes: Int)] {
        var blocks: [(stage: SleepStage, minutes: Int)] = []
        var remaining = duration
        func appended(_ stage: SleepStage, _ minutes: Double) {
            let value = min(remaining, max(2, Int(minutes.rounded())))
            guard value > 0 else { return }
            if let last = blocks.last, last.stage == stage {
                blocks[blocks.count - 1].minutes += value
            } else {
                blocks.append((stage, value))
            }
            remaining -= value
        }
        var cycle = 0
        while remaining > 0 {
            let progress = Double(cycle)
            appended(.light, random.uniform(13...24))
            appended(.deep, max(0, (44 - 13 * progress)) * depth * random.uniform(0.8...1.2))
            appended(.light, random.uniform(16...30))
            appended(.rem, min(38, 9 + 9 * progress) * random.uniform(0.8...1.2))
            if remaining > 20, random.chance(min(0.95, 0.3 * fragmentation)) {
                appended(.awake, random.uniform(2...5) * max(1, fragmentation))
            }
            cycle += 1
        }
        // Ninguém termina a noite registrado como acordado ou em sono profundo de 2 minutos.
        while let last = blocks.last, last.stage == .awake || (last.minutes < 4 && blocks.count > 1) {
            blocks.removeLast()
        }
        return blocks
    }

    // MARK: Geração

    public func generate() -> DemoDataset {
        var dataset = DemoDataset()
        guard scenario.historyDays > 0 else { return dataset }
        let today = LocalDay(now, in: timeZone)
        let end = dataEnd
        let first = today.adding(days: -(scenario.historyDays - 1))

        var current = profile(for: first, today: today)
        for offset in 0..<scenario.historyDays {
            let day = first.adding(days: offset)
            let next = profile(for: day.adding(days: 1), today: today)
            appendDay(current, next: next, isRecent: day.days(until: today) < 30, until: end, to: &dataset)
            current = next
        }
        return dataset
    }

    private func appendDay(
        _ profile: Profile, next: Profile, isRecent: Bool, until end: Date, to dataset: inout DemoDataset
    ) {
        let day = profile.day
        var random = SeededGenerator(seed: seed ^ (UInt64(day.key) &* 0xC2B2_AE3D))

        // O dia tem, no máximo, 1440 minutos; converte uma vez e usa deslocamentos simples.
        let midnight = day.start(in: timeZone)
        let offset = timeZone.secondsFromGMT(for: midnight)
        func instant(_ minute: Int) -> Date { midnight.addingTimeInterval(TimeInterval(minute * 60)) }
        let lastMinute = Int((end.timeIntervalSince(midnight) / 60).rounded(.down))
        guard lastMinute >= 0 else { return }

        // Sono
        if profile.sleepEnd <= lastMinute {
            var cursor = instant(profile.sleepStart)
            let segments = profile.blocks.map { block in
                defer { cursor = cursor.addingTimeInterval(TimeInterval(block.minutes * 60)) }
                return SleepSegment(stage: block.stage, start: cursor, minutes: block.minutes)
            }
            dataset.sleep.append(
                SleepSession(
                    day: day, start: instant(profile.sleepStart), end: cursor, segments: segments,
                    utcOffset: offset, origin: .demo))
        }

        func stage(at minute: Int) -> SleepStage? {
            if minute < profile.sleepEnd {
                guard minute >= profile.sleepStart else { return nil }
                var cursor = profile.sleepStart
                for block in profile.blocks {
                    cursor += block.minutes
                    if minute < cursor { return block.stage }
                }
                return nil
            }
            return minute - 1_440 >= next.sleepStart ? .light : nil
        }

        // Passos em blocos de 15 minutos
        var weights = [Double](repeating: 0, count: 96)
        for quarter in 0..<96 {
            let minute = quarter * 15
            guard stage(at: minute) == nil, minute >= profile.sleepEnd else { continue }
            let hour = Double(minute) / 60
            func bump(_ center: Double, _ width: Double, _ height: Double) -> Double {
                height * exp(-pow((hour - center) / width, 2))
            }
            let shape =
                0.16 + bump(8, 0.7, 1.1) + bump(12.4, 0.8, 1.0) + bump(17.8, 0.9, 1.2) + bump(20, 0.8, 0.45)
            weights[quarter] = random.chance(0.24) ? 0 : shape * random.uniform(0.35...1.65)
        }
        let weightTotal = max(0.001, weights.reduce(0, +))
        var steps = weights.map { Int(($0 / weightTotal * profile.stepTarget).rounded()) }
        if let workout = profile.workout {
            for quarter in (workout.start / 15)..<min(96, (workout.start + workout.duration) / 15 + 1) {
                steps[quarter] = workout.isRun ? random.integer(1_900...2_250) : random.integer(90...260)
            }
        }
        let stepSize = isRecent ? 1 : 4
        for quarter in stride(from: 0, to: 96, by: stepSize) where quarter * 15 <= lastMinute {
            let count = steps[quarter..<quarter + stepSize].reduce(0, +)
            guard count > 0 else { continue }
            let isWorkout = profile.workout.map {
                quarter * 15 >= $0.start - 15 && quarter * 15 <= $0.start + $0.duration
            }
            dataset.activity.append(
                ActivityInterval(
                    start: instant(quarter * 15), duration: TimeInterval(stepSize * 900), steps: count,
                    distanceMeters: (Double(count) * 0.71).rounded(),
                    activeEnergy: ((Double(count) * 0.034 + (isWorkout == true ? 55 : 0)) * 100).rounded() / 100,
                    day: day, utcOffset: offset, origin: .demo))
        }

        // Frequência cardíaca
        let resting = profile.restingHeartRate
        var drift = 0.0
        for minute in stride(from: 0, to: 1_440, by: isRecent ? 5 : 30) where minute <= lastMinute {
            drift = drift * 0.8 + random.normal(mean: 0, deviation: 1.5)
            let value: Double
            if let stage = stage(at: minute) {
                let length = max(1, profile.sleepEnd - profile.sleepStart)
                let progress = minute < profile.sleepEnd ? Double(minute - profile.sleepStart) / Double(length) : 0
                let valley = 8 * pow(progress - 0.62, 2) * 2.2
                let byStage: Double =
                    switch stage {
                    case .deep: 0
                    case .light: 1.8
                    case .rem: 4.5
                    case .awake: 13
                    }
                value = resting + valley + byStage + drift * 0.6
            } else {
                let hour = Double(minute) / 60
                let recent = Double(steps[max(0, minute / 15 - 1)...min(95, minute / 15)].reduce(0, +))
                var level = resting + 15 + 4 * sin((hour - 9) / 24 * 2 * .pi) + min(38, recent * 0.028) + drift * 1.6
                if let workout = profile.workout {
                    let elapsed = Double(minute - workout.start)
                    let total = Double(workout.duration)
                    if elapsed >= 0, elapsed <= total {
                        let ramp = min(1, elapsed / 10)
                        level = resting + 20 + (workout.peakHeartRate - resting - 20) * ramp
                            + 6 * sin(elapsed / 4) + drift
                    } else if elapsed > total, elapsed < total + 40 {
                        level += (workout.peakHeartRate - 95) * exp(-(elapsed - total) / 13)
                    }
                }
                value = level
            }
            dataset.samples.append(
                sample(.heartRate, instant(minute), 300, value.rounded(), day, offset))
        }

        // HRV por hora e estresse a cada 30 minutos
        for minute in stride(from: 0, to: 1_440, by: isRecent ? 30 : 60) where minute <= lastMinute {
            let asleep = stage(at: minute) != nil
            if minute % 60 == 0 {
                let hrv = profile.hrv * (asleep ? 1.06 : 0.76) * random.uniform(0.84...1.16)
                dataset.samples.append(
                    sample(.heartRateVariability, instant(minute), 1_800, hrv.rounded(), day, offset))
            }
            let hour = Double(minute) / 60
            let working = exp(-pow((hour - 15) / 4.2, 2)) * 15
            let stress = asleep ? profile.stress * 0.42 : profile.stress * 0.9 + working
            dataset.samples.append(
                sample(
                    .stress, instant(minute), 1_800,
                    min(95, max(5, stress * random.uniform(0.8...1.2))).rounded(), day, offset))
        }

        // SpO₂: mínima e máxima por hora, com menos leituras durante o dia
        for hour in 0..<24 where hour * 60 <= lastMinute {
            guard stage(at: hour * 60) != nil || random.chance(0.45) else { continue }
            let high = Double(random.integer(97...99))
            let low = high - Double(random.integer(1...4))
            dataset.samples.append(
                MetricSample(
                    metric: .oxygenSaturation, start: instant(hour * 60), duration: 3_600,
                    value: (low + high) / 2, minimum: low, maximum: high, day: day, utcOffset: offset,
                    origin: .demo))
        }
    }

    private func sample(
        _ metric: MetricKind, _ start: Date, _ duration: TimeInterval, _ value: Double, _ day: LocalDay,
        _ offset: Int
    ) -> MetricSample {
        MetricSample(
            metric: metric, start: start, duration: duration, value: value, day: day, utcOffset: offset,
            origin: .demo)
    }
}
