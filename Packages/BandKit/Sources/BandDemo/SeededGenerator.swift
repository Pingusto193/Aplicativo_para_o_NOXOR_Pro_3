import Foundation

/// Gerador determinístico (SplitMix64): a mesma semente produz sempre o mesmo dia fictício.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func uniform(_ range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &self)
    }

    mutating func integer(_ range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    mutating func chance(_ probability: Double) -> Bool { uniform(0...1) < probability }

    /// Distribuição normal, limitada a três desvios para não gerar valores absurdos.
    mutating func normal(mean: Double, deviation: Double) -> Double {
        let u = max(1e-12, uniform(0...1))
        let v = uniform(0...1)
        let z = (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
        return mean + deviation * min(3, max(-3, z))
    }
}
