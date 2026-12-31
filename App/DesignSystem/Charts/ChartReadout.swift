import SwiftUI

/// Leitura fixa acima dos gráficos: mostra o resumo ou o ponto sob o dedo, sem mexer no layout.
struct ChartReadout: View {
    let label: String
    let value: String
    var unit: String?
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Figure(value: value, unit: unit)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Os valores de um gráfico em forma de tabela.
struct ValueTable: Identifiable {
    struct Row: Identifiable {
        let id = UUID()
        let label: String
        let value: String
        var detail: String?
    }

    let id = UUID()
    let title: String
    let subtitle: String
    let rows: [Row]
}

/// Botão que abre a tabela. Todo gráfico tem um: nenhum valor depende de acertar o toque.
struct ShowValuesButton: View {
    let table: ValueTable
    @State private var presented: ValueTable?

    var body: some View {
        Button {
            presented = table
        } label: {
            Label("Ver valores", systemImage: "tablecells")
                .font(.footnote.weight(.medium))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.accent)
        .frame(minHeight: 32)
        .contentShape(.rect)
        .sheet(item: $presented) { ValueTableView(table: $0) }
    }
}

private struct ValueTableView: View {
    let table: ValueTable
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(table.rows) { row in
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.label)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(row.value).monospacedDigit().fontWeight(.medium)
                                if let detail = row.detail {
                                    Text(detail).font(.caption).monospacedDigit()
                                        .foregroundStyle(Palette.secondaryText)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .listRowBackground(Palette.surface)
                } header: {
                    Text(table.subtitle)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle(table.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fechar") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
