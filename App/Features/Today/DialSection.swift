import BandAnalytics
import BandCore
import BandDashboard
import SwiftUI

/// O dia em um olhar: mostrador de 24 horas e a legenda, que também traz os totais.
struct DialSection: View {
    let snapshot: TodaySnapshot
    let nowMinute: Int

    var body: some View {
        VStack(spacing: Spacing.regular) {
            DayDial(
                timeline: DayTimeline(
                    night: snapshot.night, heartRate: snapshot.heartRate, hourlySteps: snapshot.hourlySteps),
                nowMinute: nowMinute, latestHeartRate: snapshot.latestHeartRate
            )
            .padding(.horizontal, 2)

            HStack(alignment: .top, spacing: Spacing.small) {
                item(
                    "Sono", shape: .arc, color: Palette.sleep,
                    value: snapshot.night.map { DurationText.minutes(Double($0.asleepMinutes)) })
                item(
                    "Passos", shape: .bar, color: Palette.activity,
                    value: snapshot.activity.map { NumberText.grouped($0.steps) })
                item("FC média", shape: .line, color: Palette.heart, value: averageHeartRate)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.small)
    }

    private var averageHeartRate: String? {
        Statistics.mean(snapshot.heartRate.filter { $0.quality == .plausible }.map(\.value))
            .map { "\(Int($0.rounded())) bpm" }
    }

    private func item(_ label: String, shape: LegendKey.Shape, color: Color, value: String?) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                LegendKey(shape: shape, color: color)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            Text(value ?? "–")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.text)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
