import BandBluetooth
import BandCore
import BandDashboard
import BandSync
import SwiftUI

/// Registro da comunicação. Fica só na memória e some quando o app fecha.
struct LogView: View {
    @Environment(BandController.self) private var band
    @Environment(DataSource.self) private var source

    private enum Filter: String, CaseIterable, Identifiable {
        case all, traffic, problems
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: "Tudo"
            case .traffic: "Comandos"
            case .problems: "Problemas"
            }
        }
    }

    @State private var entries: [BandLog.Entry] = []
    @State private var revision = -1
    @State private var filter: Filter = .all

    /// Mostrar tudo pesaria na rolagem; o compartilhamento leva o registro inteiro.
    private static let visibleLimit = 400

    private var visible: [BandLog.Entry] {
        let newestFirst = entries.reversed()
        let matching = newestFirst.lazy.filter { isShown($0.kind) }
        return Array(matching.prefix(Self.visibleLimit))
    }

    private func isShown(_ kind: BandLog.Entry.Kind) -> Bool {
        switch filter {
        case .all: true
        case .traffic: kind == .sent || kind == .received
        case .problems: kind == .warning || kind == .failure
        }
    }

    var body: some View {
        Page {
            if source.isDemo { SimulatedNotice() }
            SegmentPicker(title: "Filtro", options: Filter.allCases, selection: $filter, label: \.title)
            if visible.isEmpty {
                EmptyMessage(
                    symbol: "text.alignleft", title: "Nada registrado",
                    detail: "Conecte a pulseira ou rode o teste guiado para ver a conversa entre ela e o app.")
            } else {
                Card(padding: Spacing.medium) {
                    LazyVStack(alignment: .leading, spacing: Spacing.medium) {
                        ForEach(visible) { LogRow(entry: $0, zone: source.clock.timeZone()) }
                    }
                }
            }
        }
        .navigationTitle("Registro")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Opções", systemImage: "ellipsis.circle") {
                    ShareLink(
                        item: file(includingHealthData: false), preview: SharePreview("Registro sem medições")
                    ) { Label("Compartilhar sem medições", systemImage: "square.and.arrow.up") }
                    ShareLink(
                        item: file(includingHealthData: true), preview: SharePreview("Registro completo")
                    ) { Label("Compartilhar com medições", systemImage: "heart.text.square") }
                    Button("Limpar registro", systemImage: "trash", role: .destructive) {
                        band.log.clear()
                        entries = []
                    }
                }
                .disabled(entries.isEmpty)
            }
        }
        .task { await follow() }
    }

    /// O registro é escrito fora da tela; esta leitura periódica evita um redesenho por pacote.
    private func follow() async {
        while !Task.isCancelled {
            if band.log.revision != revision {
                // A primeira leitura pode ter centenas de linhas; só as novas chegam deslizando.
                withAnimation(revision < 0 ? nil : Motion.standard) { entries = band.log.entries }
                revision = band.log.revision
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private func file(includingHealthData: Bool) -> LogFile {
        LogFile(
            name: "registro-\(source.clock.today.isoString)\(source.isDemo ? "-SIMULADO" : "").txt",
            log: band.log, includesHealthData: includingHealthData)
    }
}

/// O texto é montado só quando a pessoa escolhe enviar.
nonisolated struct LogFile: Transferable, Sendable {
    let name: String
    let log: BandLog
    let includesHealthData: Bool

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { file in
            Data(file.log.text(includingHealthData: file.includesHealthData).utf8)
        }
        .suggestedFileName { $0.name }
    }
}

private struct LogRow: View {
    let entry: BandLog.Entry
    let zone: TimeZone

    private var symbol: (name: String, color: Color, label: String) {
        switch entry.kind {
        case .info: ("info.circle", Palette.tertiaryText, "Informação")
        case .sent: ("arrow.up.right", Palette.accent, "Enviado")
        case .received: ("arrow.down.left", Palette.secondaryText, "Recebido")
        case .warning: ("exclamationmark.triangle.fill", Palette.caution, "Aviso")
        case .failure: ("xmark.octagon.fill", Palette.critical, "Falha")
        }
    }

    private var hexadecimal: String? {
        entry.bytes.map { bytes in
            bytes.map { byte in
                let text = String(byte, radix: 16, uppercase: true)
                return text.count == 1 ? "0" + text : text
            }.joined(separator: " ")
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: symbol.name)
                .font(.caption2.weight(.bold))
                .foregroundStyle(symbol.color)
                .frame(width: 16)
                .accessibilityLabel(symbol.label)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.text).font(.footnote)
                    Spacer()
                    Text(time).font(.caption2.monospacedDigit()).foregroundStyle(Palette.tertiaryText)
                }
                if let hexadecimal {
                    Text(hexadecimal)
                        .font(.caption2.monospaced())
                        .foregroundStyle(Palette.secondaryText)
                        .textSelection(.enabled)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        let seconds = (Int(entry.date.timeIntervalSince1970) + zone.secondsFromGMT(for: entry.date)) % 60
        return "\(DateText.clock(entry.date, in: zone)):\(seconds < 10 ? "0" : "")\(seconds)"
    }
}
