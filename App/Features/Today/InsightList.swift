import BandAnalytics
import SwiftUI

/// Observações geradas no aparelho. O método de cada uma fica à vista.
struct InsightList: View {
    let insights: [Insight]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                ForEach(Array(insights.enumerated()), id: \.element.id) { index, insight in
                    if index > 0 { Divided() }
                    row(insight).cascade(index)
                }
            }
        }
    }

    private func row(_ insight: Insight) -> some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            Image(systemName: insight.topic.symbol)
                .bouncesOnReveal()
                .font(.footnote.weight(.semibold))
                .foregroundStyle(insight.topic.color)
                .frame(width: 20)
                .padding(.top, 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(insight.title).font(.body.weight(.semibold))
                Text(insight.detail)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                Text(insight.method)
                    .font(.caption)
                    .foregroundStyle(Palette.tertiaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Insight.Topic {
    var symbol: String {
        switch self {
        case .sleep: MetricStyle.sleep.symbol
        case .heart: MetricStyle.heart.symbol
        case .activity: MetricStyle.activity.symbol
        case .band: "dot.radiowaves.left.and.right"
        }
    }

    var color: Color {
        switch self {
        case .sleep: Palette.sleep
        case .heart: Palette.heart
        case .activity: Palette.activity
        case .band: Palette.secondaryText
        }
    }
}
