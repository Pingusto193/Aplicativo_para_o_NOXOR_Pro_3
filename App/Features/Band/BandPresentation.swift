import BandBluetooth
import BandCore
import BandDashboard
import BandSync
import SwiftUI

/// Tradução da situação da pulseira em símbolo, tom e texto curto, igual em todas as telas.
struct BandPresentation {
    let symbol: String
    let tone: StatusLabel.Tone
    let title: String
    let detail: String
    /// Fração concluída, durante uma sincronização.
    var progress: Double?
    /// O rádio está trabalhando agora.
    var isWorking = false

    init(_ status: BandStatus, clock: BandClock) {
        let updated = status.lastSync.map {
            "Atualizado \(DateText.elapsed(since: $0, now: clock.now(), in: clock.timeZone()))"
        }
        title = status.state.title
        detail = status.state.detail
        switch status.state {
        case .syncCompleted, .connected:
            symbol = "checkmark.circle.fill"
            tone = .positive
            summary = updated ?? "Conectada"
        case .syncing(let sync):
            symbol = "arrow.triangle.2.circlepath"
            tone = .neutral
            progress = sync.fraction
            isWorking = true
            summary = "Sincronizando"
        case .scanning:
            symbol = "dot.radiowaves.left.and.right"
            tone = .neutral
            isWorking = true
            summary = "Buscando"
        case .connecting, .identifyingProtocol:
            symbol = "dot.radiowaves.left.and.right"
            tone = .neutral
            isWorking = true
            summary = "Conectando"
        case .disconnected(.neverPaired):
            symbol = "plus.circle.fill"
            tone = .neutral
            summary = "Conectar pulseira"
        case .disconnected(.byUser):
            symbol = "pause.circle.fill"
            tone = .neutral
            summary = updated ?? "Desconectada por você"
        case .disconnected:
            symbol = "wifi.slash"
            tone = .caution
            summary = updated.map { "Fora de alcance · \($0.lowercasedFirst)" } ?? "Fora de alcance"
        case .bluetoothUnavailable(.starting):
            symbol = "hourglass"
            tone = .neutral
            summary = "Aguardando o Bluetooth"
        case .bluetoothUnavailable:
            symbol = "antenna.radiowaves.left.and.right.slash"
            tone = .caution
            summary = "Bluetooth indisponível"
        case .permissionDenied:
            symbol = "lock.fill"
            tone = .caution
            summary = "Bluetooth sem permissão"
        case .incompatible:
            symbol = "xmark.octagon.fill"
            tone = .critical
            summary = "Dispositivo incompatível"
        case .communicationError:
            symbol = "exclamationmark.triangle.fill"
            tone = .caution
            summary = "Falha na comunicação"
        }
    }

    /// Texto de uma linha para a tela Hoje.
    let summary: String
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

extension BatteryReading {
    var symbol: String {
        if isCharging { return "battery.100percent.bolt" }
        return switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

/// Situação da pulseira na tela Hoje. Tocar abre a tela da pulseira.
struct BandStatusPill: View {
    @Environment(DataSource.self) private var source
    /// A tela da pulseira cresce a partir daqui.
    let cards: Namespace.ID
    private static let zoom = "pulseira"

    var body: some View {
        let status = source.provider.status
        let presentation = BandPresentation(status, clock: source.clock)
        NavigationLink {
            BandView().zoomDestination(Self.zoom, in: cards)
        } label: {
            HStack(spacing: Spacing.small) {
                ZStack {
                    if let progress = presentation.progress {
                        ProgressRing(value: progress)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Image(systemName: presentation.symbol)
                            .contentTransition(.symbolEffect(.replace))
                            .worksWhile(presentation.isWorking)
                            .foregroundStyle(presentation.tone.color)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(presentation.summary)
                    .foregroundStyle(Palette.text)
                    .contentTransition(.opacity)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let battery = status.battery {
                    Palette.hairline.frame(width: 1, height: 14)
                    Image(systemName: battery.symbol)
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(Palette.secondaryText)
                    RollingText("\(battery.level)%").monospacedDigit().foregroundStyle(Palette.secondaryText)
                }
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Palette.surface, in: .capsule)
            .overlay { Capsule().strokeBorder(Palette.hairline, lineWidth: 1) }
            .contentShape(.capsule)
            .zoomSource(Self.zoom, in: cards)
            .animation(Motion.standard, value: presentation.summary)
        }
        .buttonStyle(.cardPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pulseira")
        .accessibilityValue(
            presentation.summary + (status.battery.map { ", bateria em \($0.level)%" } ?? ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("situacao-pulseira")
    }
}
