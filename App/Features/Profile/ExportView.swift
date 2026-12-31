import BandCore
import BandDashboard
import BandPersistence
import BandSync
import SwiftUI

/// Exportação em arquivos abertos, feita no próprio aparelho.
struct ExportView: View {
    @Environment(DataSource.self) private var source

    private enum Span: String, CaseIterable, Identifiable {
        case month, quarter, year, everything
        var id: String { rawValue }
        var title: String {
            switch self {
            case .month: "30 dias"
            case .quarter: "90 dias"
            case .year: "1 ano"
            case .everything: "Tudo"
            }
        }
        var days: Int? {
            switch self {
            case .month: 30
            case .quarter: 90
            case .year: 365
            case .everything: nil
            }
        }
    }

    private enum Phase: Equatable {
        case idle, exporting, failed
        case ready(URL)
    }

    @State private var format: HealthExporter.Format = .csv
    @State private var span: Span = .everything
    @State private var statistics: StoreStatistics?
    @State private var phase: Phase = .idle

    private static let folder = FileManager.default.temporaryDirectory.appending(path: "exportacao")

    var body: some View {
        Page {
            Card {
                VStack(alignment: .leading, spacing: Spacing.regular) {
                    Text("Período").font(Typography.section)
                    SegmentPicker(title: "Período", options: Span.allCases, selection: $span, label: \.title)
                    Text("Formato").font(Typography.section)
                    ForEach(HealthExporter.Format.allCases) { formatRow($0) }
                }
            }
            action
            Text(
                source.isDemo
                    ? "Os arquivos da demonstração começam com DEMONSTRACAO e cada linha é marcada como fictícia."
                    : "O arquivo é criado neste iPhone, protegido pela senha, e apagado quando você sair desta tela. Depois de compartilhar, a cópia enviada fica por sua conta."
            )
            .font(.footnote)
            .foregroundStyle(Palette.secondaryText)
        }
        .navigationTitle("Exportar")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: source.provider.dataRevision) {
            statistics = try? await source.provider.store.statistics()
        }
        .onChange(of: format) { reset() }
        .onChange(of: span) { reset() }
        .onDisappear { reset() }
    }

    private func formatRow(_ option: HealthExporter.Format) -> some View {
        Button {
            format = option
        } label: {
            HStack(spacing: Spacing.medium) {
                Image(systemName: format == option ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(format == option ? Palette.accent : Palette.tertiaryText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option == .csv ? "Planilha (CSV)" : "Dados completos (JSON)")
                        .foregroundStyle(Palette.text)
                    Text(
                        option == .csv
                            ? "Abre direto no Excel, com vírgula decimal." : "Para programas e para guardar uma cópia."
                    )
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(format == option ? .isSelected : [])
    }

    @ViewBuilder private var action: some View {
        switch phase {
        case .ready(let url):
            ShareLink(item: url) { Text("Compartilhar arquivo") }
                .buttonStyle(.primaryAction)
                .accessibilityIdentifier("compartilhar-arquivo")
            Text(url.lastPathComponent)
                .font(.footnote.monospaced())
                .foregroundStyle(Palette.secondaryText)
        case .idle, .exporting, .failed:
            if phase == .failed {
                StatusLabel(
                    text: "Não foi possível criar o arquivo. Verifique o espaço livre e tente de novo.",
                    symbol: "exclamationmark.triangle.fill", tone: .caution)
            }
            Button(phase == .exporting ? "Gerando…" : "Gerar arquivo") { Task { await export() } }
                .buttonStyle(.primaryAction)
                .disabled(phase == .exporting || range == nil)
                .accessibilityIdentifier("gerar-arquivo")
            if statistics != nil, range == nil {
                Text("Ainda não há medições para exportar.")
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
    }

    private var range: DayRange? {
        guard let first = statistics?.firstDay, let last = statistics?.lastDay else { return nil }
        guard let days = span.days else { return DayRange(first: first, last: last) }
        return DayRange(endingAt: max(last, source.clock.today), count: days)
    }

    private func export() async {
        guard let range else { return }
        phase = .exporting
        do {
            let url = try await HealthExporter(store: source.provider.store).export(
                format, in: range, to: Self.folder, now: source.clock.now(), timeZone: source.clock.timeZone())
            phase = .ready(url)
        } catch {
            phase = .failed
        }
    }

    private func reset() {
        try? FileManager.default.removeItem(at: Self.folder)
        if phase != .exporting { phase = .idle }
    }
}
