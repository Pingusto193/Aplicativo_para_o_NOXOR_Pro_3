import BandCore
import BandProtocol
import Foundation

/// Tradução entre a família de protocolo QC (QWatch Pro) e o domínio do app.
///
/// Regras de conversão de tempo: a pulseira conta minutos a partir da meia-noite do relógio
/// que recebeu do telefone. Aqui esses minutos viram instantes absolutos no fuso atual, e
/// posições que ainda não aconteceram são descartadas.
public struct QCBandDriver: BandDriver {
    public let protocolID = QCGATT.protocolID
    public let historyDepth = 7

    private let session: BandSession
    private let origin: DataOrigin
    private let opensDetailedSession: Bool
    private let memory = Memory()

    /// - Parameter opensDetailedSession: envia a abertura de sessão antes de ler sono e SpO₂.
    ///   Só deve ser verdadeiro com autorização da pessoa e depois que o diagnóstico mostrar que
    ///   esta pulseira não responde sem isso.
    public init(
        session: BandSession, origin: DataOrigin = .deviceHistory, opensDetailedSession: Bool = false
    ) {
        self.session = session
        self.origin = origin
        self.opensDetailedSession = opensDetailedSession
    }

    /// O que se aprendeu nesta conexão.
    private actor Memory {
        var layouts: [DataCategory: SlotHistoryCollector.Layout] = [:]
        var triedLearning: Set<DataCategory> = []
        var openedDetailedSession = false

        func learn(_ layout: SlotHistoryCollector.Layout?, for category: DataCategory) {
            if let layout { layouts[category] = layout }
        }

        /// Verdadeiro só na primeira vez.
        func shouldTryLearning(_ category: DataCategory) -> Bool {
            layouts[category] == nil && triedLearning.insert(category).inserted
        }

        func shouldOpenDetailedSession() -> Bool {
            defer { openedDetailedSession = true }
            return !openedDetailedSession
        }
    }

    public func deliversAllDaysAtOnce(_ category: DataCategory) -> Bool {
        category == .oxygenSaturation || category == .sleep
    }

    public func readBattery(clock: BandClock) async throws -> BatteryReading {
        let battery = try await session.perform(.battery, collecting: QCBattery.collector)
        return BatteryReading(
            date: clock.now(), level: battery.level, isCharging: battery.isCharging, origin: origin)
    }

    public func fetch(
        _ category: DataCategory, day: LocalDay, clock: BandClock
    ) async throws -> BandBatch {
        let daysAgo = day.days(until: clock.today)
        var batch = BandBatch()
        switch category {
        case .battery:
            batch.battery = try await readBattery(clock: clock)

        case .heartRate:
            let timeline = try await session.perform(
                .heartRateHistory(day: day), collecting: HeartRateHistoryCollector())
            if let reported = timeline.reportedDay, reported != day {
                batch.remarks.append("A pulseira devolveu \(reported) quando o app pediu \(day)")
            }
            batch.isComplete = timeline.isComplete
            batch.samples = samples(
                .heartRate, timeline: timeline, day: timeline.reportedDay ?? day, clock: clock)

        case .stress:
            let timeline = try await slotTimeline(.stress, daysAgo: daysAgo)
            batch.isComplete = timeline.isComplete
            batch.samples = samples(.stress, timeline: timeline, day: day, clock: clock)

        case .heartRateVariability:
            let timeline = try await slotTimeline(.heartRateVariability, daysAgo: daysAgo)
            batch.isComplete = timeline.isComplete
            batch.samples = samples(.heartRateVariability, timeline: timeline, day: day, clock: clock)

        case .activity:
            let history = try await session.perform(
                .activityHistory(daysAgo: daysAgo), collecting: ActivityHistoryCollector())
            batch.isComplete = history.isComplete
            batch.activity = intervals(history, clock: clock)
            if let other = history.records.first(where: { $0.day != day }) {
                batch.remarks.append(
                    "Relógio da pulseira divergente: registro de \(other.day) ao pedir \(day)")
            }
            if daysAgo == 0, let total = try? await todayTotal(clock: clock) {
                batch.totals = [total]
            }

        case .oxygenSaturation, .sleep:
            batch = try await fetchAll(category, clock: clock)
        }
        return batch
    }

    /// Estresse e HRV. A resposta de "hoje" pode ser ambígua; por isso, uma vez por conexão, o dia
    /// anterior é consultado antes, só para aprender o formato que esta pulseira usa.
    private func slotTimeline(_ category: DataCategory, daysAgo: Int) async throws -> QCTimeline {
        if daysAgo == 0, await memory.shouldTryLearning(category) {
            let yesterday = try? await request(category, daysAgo: 1)
            await memory.learn(yesterday?.layout, for: category)
        }
        let timeline = try await request(category, daysAgo: daysAgo)
        if daysAgo > 0 { await memory.learn(timeline.layout, for: category) }
        return timeline
    }

    private func request(_ category: DataCategory, daysAgo: Int) async throws -> QCTimeline {
        let layout = await memory.layouts[category]
        return category == .stress
            ? try await session.perform(
                .stressHistory(daysAgo: daysAgo),
                collecting: SlotHistoryCollector.stress(daysAgo: daysAgo, knownLayout: layout))
            : try await session.perform(
                .hrvHistory(daysAgo: daysAgo),
                collecting: SlotHistoryCollector.hrv(daysAgo: daysAgo, knownLayout: layout))
    }

    public func fetchAll(_ category: DataCategory, clock: BandClock) async throws -> BandBatch {
        if opensDetailedSession, await memory.shouldOpenDetailedSession() {
            await session.openDetailedSession()
        }
        var batch = BandBatch()
        switch category {
        case .oxygenSaturation:
            let days = try await session.perform(.oxygenHistory, collecting: BulkCollector.oxygen)
            batch.samples = days.flatMap { oxygenSamples($0, clock: clock) }
        case .sleep:
            let nights = try await session.perform(.sleepHistory, collecting: BulkCollector.sleep)
            for night in nights {
                if let sleep = sleepSession(night, clock: clock) { batch.sleep.append(sleep) }
                if night.unexplainedMinutes != 0 {
                    batch.remarks.append(
                        "Noite de \(night.daysAgo) dia(s) atrás: \(night.unexplainedMinutes) min sem estágio")
                }
            }
        default:
            break
        }
        return batch
    }

    // MARK: Conversões

    private func samples(
        _ metric: MetricKind, timeline: QCTimeline, day: LocalDay, clock: BandClock
    ) -> [MetricSample] {
        let zone = clock.timeZone()
        let now = clock.now()
        return timeline.points.compactMap { point in
            let start = day.date(minutesFromMidnight: point.minute, in: zone)
            guard start <= now else { return nil }
            return MetricSample(
                metric: metric, start: start,
                duration: TimeInterval(timeline.intervalMinutes * 60),
                value: Double(point.value), day: day,
                utcOffset: zone.secondsFromGMT(for: start), origin: origin)
        }
    }

    private func oxygenSamples(_ record: QCOxygenDay, clock: BandClock) -> [MetricSample] {
        let zone = clock.timeZone()
        let now = clock.now()
        let day = clock.today.adding(days: -record.daysAgo)
        return record.hours.compactMap { hour in
            let start = day.date(minutesFromMidnight: hour.hour * 60, in: zone)
            guard start <= now else { return nil }
            // A pulseira informa apenas os extremos da hora; o valor central é a média dos dois.
            return MetricSample(
                metric: .oxygenSaturation, start: start, duration: 3_600,
                value: Double(hour.minimum + hour.maximum) / 2,
                minimum: Double(hour.minimum), maximum: Double(hour.maximum), day: day,
                utcOffset: zone.secondsFromGMT(for: start), origin: origin)
        }
    }

    private func intervals(_ history: QCActivityHistory, clock: BandClock) -> [ActivityInterval] {
        let zone = clock.timeZone()
        let now = clock.now()
        let minutes = history.inferredRecordMinutes
        return history.records.compactMap { record in
            let start = record.day.date(minutesFromMidnight: record.quarter * 15, in: zone)
            guard start <= now else { return nil }
            return ActivityInterval(
                start: start, duration: TimeInterval(minutes * 60), steps: record.steps,
                distanceMeters: Double(record.distanceMeters), activeEnergy: record.kilocalories,
                day: record.day, utcOffset: zone.secondsFromGMT(for: start), origin: origin)
        }
    }

    private func todayTotal(clock: BandClock) async throws -> DailyActivityTotal {
        let summary = try await session.perform(.todaySummary, collecting: QCTodaySummary.collector)
        return DailyActivityTotal(
            day: clock.today, steps: summary.steps, distanceMeters: Double(summary.distanceMeters),
            activeEnergy: summary.kilocalories, capturedAt: clock.now(), origin: origin)
    }

    private func sleepSession(_ night: QCNight, clock: BandClock) -> SleepSession? {
        guard !night.blocks.isEmpty, night.endMinute > night.startMinute else { return nil }
        let zone = clock.timeZone()
        let wakeDay = clock.today.adding(days: -night.daysAgo)
        let start = wakeDay.date(minutesFromMidnight: night.startMinute, in: zone)
        let end = wakeDay.date(minutesFromMidnight: night.endMinute, in: zone)
        guard end <= clock.now().addingTimeInterval(3_600) else { return nil }

        var cursor = start
        var segments: [SleepSegment] = []
        for block in night.blocks {
            // Um código desconhecido não vira estágio, mas o tempo dele continua contando.
            if let stage = block.stage {
                segments.append(SleepSegment(stage: stage, start: cursor, minutes: block.minutes))
            }
            cursor = cursor.addingTimeInterval(TimeInterval(block.minutes * 60))
        }
        guard !segments.isEmpty else { return nil }
        return SleepSession(
            day: wakeDay, start: start, end: end, segments: segments,
            utcOffset: zone.secondsFromGMT(for: end), origin: origin)
    }
}
