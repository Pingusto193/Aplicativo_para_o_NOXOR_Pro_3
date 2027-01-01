import BandCore
import SwiftUI

/// Catálogo de medições: origem, coleta, limitações e o quanto cada uma já foi validada.
struct QualityView: View {
    var body: some View {
        SettingsList {
            Section {
                Text(
                    "Nenhuma medição foi validada ainda com uma NOXOR Pro 3. O protocolo vem de pulseiras da mesma família e precisa ser confirmado na sua, pelo teste guiado e pela comparação com o QWatch Pro."
                )
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
            }
            ForEach(MetricDescriptor.Topic.allCases, id: \.self) { topic in
                Section(topic.rawValue) {
                    ForEach(MetricCatalog.all.filter { $0.topic == topic }) { descriptor in
                        NavigationLink {
                            Page { Card { MetricFacts(descriptor: descriptor) } }
                                .navigationTitle(descriptor.name)
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(descriptor.name).foregroundStyle(Palette.text)
                                Text(descriptor.origin.label)
                                    .font(.footnote)
                                    .foregroundStyle(Palette.secondaryText)
                                Text(descriptor.stage.label)
                                    .font(.footnote)
                                    .foregroundStyle(Palette.tertiaryText)
                            }
                            .accessibilityElement(children: .combine)
                            .reveal(.slide)
                        }
                    }
                }
            }
        }
        .navigationTitle("Qualidade das medições")
        .navigationBarTitleDisplayMode(.inline)
    }
}
