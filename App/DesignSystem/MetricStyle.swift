import BandCore
import BandDashboard
import SwiftUI

/// Como cada assunto aparece no app inteiro: nome, símbolo e cor andam sempre juntos.
enum MetricStyle: String, CaseIterable, Identifiable {
    case sleep, heart, variability, activity, stress, oxygen

    var id: String { rawValue }

    init(_ metric: MetricKind) {
        switch metric {
        case .heartRate: self = .heart
        case .heartRateVariability: self = .variability
        case .oxygenSaturation: self = .oxygen
        case .stress: self = .stress
        }
    }

    var title: String {
        switch self {
        case .sleep: "Sono"
        case .heart: "Frequência cardíaca"
        case .variability: "HRV"
        case .activity: "Atividade"
        case .stress: "Estresse"
        case .oxygen: "SpO₂"
        }
    }

    var symbol: String {
        switch self {
        case .sleep: "moon.fill"
        case .heart: "heart.fill"
        case .variability: "waveform.path.ecg"
        case .activity: "figure.walk"
        case .stress: "gauge.with.dots.needle.33percent"
        case .oxygen: "lungs.fill"
        }
    }

    var color: Color {
        switch self {
        case .sleep: Palette.sleep
        case .heart: Palette.heart
        case .variability: Palette.variability
        case .activity: Palette.activity
        case .stress: Palette.stress
        case .oxygen: Palette.oxygen
        }
    }
}

extension MetricKind {
    var style: MetricStyle { MetricStyle(self) }

    var unit: String {
        switch self {
        case .heartRate: "bpm"
        case .heartRateVariability: "ms"
        case .oxygenSaturation: "%"
        case .stress: "de 100"
        }
    }

    /// Ficha no catálogo de medições.
    var descriptorID: String {
        switch self {
        case .heartRate: "heart_rate"
        case .heartRateVariability: "hrv"
        case .oxygenSaturation: "spo2"
        case .stress: "stress"
        }
    }

    func text(_ value: Double) -> String { NumberText.grouped(Int(value.rounded())) }

    /// Para o meio de uma frase: "73 bpm", "97%", "31".
    func textWithUnit(_ value: Double) -> String { withUnit(text(value)) }

    /// Acrescenta a unidade a um texto pronto, como "94 a 97".
    func withUnit(_ text: String) -> String {
        switch self {
        case .heartRate, .heartRateVariability: "\(text) \(unit)"
        case .oxygenSaturation: "\(text)%"
        // Não tem unidade. A escala, "de 100", só acompanha o número em destaque.
        case .stress: text
        }
    }
}

extension SleepStage {
    var title: String {
        switch self {
        case .awake: "Acordado"
        case .rem: "REM"
        case .light: "Leve"
        case .deep: "Profundo"
        }
    }

    var color: Color {
        switch self {
        case .awake: Palette.stageAwake
        case .rem: Palette.stageRem
        case .light: Palette.stageLight
        case .deep: Palette.stageDeep
        }
    }

    /// Faixa do hipnograma, de cima para baixo.
    nonisolated var lane: Int {
        switch self {
        case .awake: 0
        case .rem: 1
        case .light: 2
        case .deep: 3
        }
    }
}
