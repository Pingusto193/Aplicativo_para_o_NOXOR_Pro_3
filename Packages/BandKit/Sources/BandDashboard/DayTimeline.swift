import BandCore
import Foundation

/// As 24 horas de um dia prontas para o mostrador da tela Hoje: sono, batimentos e passos
/// alinhados no mesmo relógio.
public struct DayTimeline: Sendable {
    public struct Beat: Hashable, Sendable {
        public let minute: Int
        public let value: Double
    }

    /// Trecho dormindo, em minutos do dia. Pode começar negativo (antes da meia-noite).
    public struct SleepArc: Hashable, Sendable {
        public let start: Int
        public let end: Int
    }

    /// O que havia em um instante. `nil` quando a pulseira não registrou nada.
    public struct Reading: Hashable, Sendable {
        public let minute: Int
        public let heartRate: Int?
        public let steps: Int
        public let stage: SleepStage?
    }

    public let sleepArcs: [SleepArc]
    /// Batimentos separados onde há falha de registro, para a linha não ligar pontos distantes.
    public let heartSegments: [[Beat]]
    /// Os mesmos trechos em médias de 15 minutos: é o traço desenhado no mostrador.
    public let heartOutline: [[Beat]]
    public let heartRange: ClosedRange<Double>?
    public let hourlySteps: [Int]
    /// Passos da hora mais movimentada; é a escala das barras.
    public let peakSteps: Int
    private let night: SleepSession?

    /// Maior intervalo entre duas medições que ainda é tratado como registro contínuo.
    static let gapMinutes = 45

    public init(night: SleepSession?, heartRate: [MetricSample], hourlySteps: [Int]) {
        self.night = night
        self.hourlySteps = hourlySteps
        // Uma escala mínima evita que poucos passos pareçam muita atividade.
        peakSteps = max(1_000, hourlySteps.max() ?? 0)

        var arcs: [SleepArc] = []
        if let night {
            var cursor = night.startMinute
            for segment in night.segments {
                let end = cursor + segment.minutes
                if segment.stage.isAsleep {
                    if let last = arcs.last, last.end == cursor {
                        arcs[arcs.count - 1] = SleepArc(start: last.start, end: end)
                    } else {
                        arcs.append(SleepArc(start: cursor, end: end))
                    }
                }
                cursor = end
            }
        }
        sleepArcs = arcs

        let beats = heartRate.filter { $0.quality == .plausible }.map {
            Beat(minute: $0.minuteOfDay, value: $0.value)
        }
        heartSegments = Self.split(beats, gap: Self.gapMinutes) { $0.minute }
        heartOutline = Self.split(Self.averaged(beats, every: 15), gap: Self.gapMinutes) { $0.minute }
        let values = beats.map(\.value)
        if let low = values.min(), let high = values.max() {
            // Faixa mínima de 60 bpm: um dia calmo não vira um gráfico dramático.
            let top = max(high, low + 60)
            heartRange = (low - 4)...(top + 4)
        } else {
            heartRange = nil
        }
    }

    public var isEmpty: Bool {
        sleepArcs.isEmpty && heartSegments.isEmpty && hourlySteps.allSatisfy { $0 == 0 }
    }

    public func reading(at minute: Int) -> Reading {
        let clamped = min(1_439, max(0, minute))
        let nearest = heartSegments.joined().min {
            abs($0.minute - clamped) < abs($1.minute - clamped)
        }
        let heart = nearest.flatMap { abs($0.minute - clamped) <= Self.gapMinutes / 2 ? $0 : nil }
        return Reading(
            minute: clamped, heartRate: heart.map { Int($0.value.rounded()) },
            steps: hourlySteps.indices.contains(clamped / 60) ? hourlySteps[clamped / 60] : 0,
            stage: stage(at: clamped))
    }

    private func stage(at minute: Int) -> SleepStage? {
        guard let night else { return nil }
        // A noite pode ter começado ontem: o trecho das 23h pertence ao arco antes da meia-noite.
        let start = night.startMinute
        let position = minute < night.endMinute ? minute : minute - 1_440
        guard position >= start else { return nil }
        var cursor = start
        for segment in night.segments {
            cursor += segment.minutes
            if position < cursor { return segment.stage }
        }
        return nil
    }

    static func averaged(_ beats: [Beat], every minutes: Int) -> [Beat] {
        Dictionary(grouping: beats) { $0.minute / minutes }.sorted { $0.key < $1.key }.map { slot, items in
            Beat(
                minute: slot * minutes + minutes / 2,
                value: items.reduce(0) { $0 + $1.value } / Double(items.count))
        }
    }

    /// Divide uma sequência ordenada onde a distância entre vizinhos passa de `gap`.
    public static func split<T>(_ items: [T], gap: Int, by position: (T) -> Int) -> [[T]] {
        var result: [[T]] = []
        for item in items {
            if let last = result.last?.last, position(item) - position(last) <= gap {
                result[result.count - 1].append(item)
            } else {
                result.append([item])
            }
        }
        return result
    }
}
