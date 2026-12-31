import Charts
import SwiftUI
import UIKit

/// Superfície invisível que lê o dedo sobre um gráfico. Tocar mostra um ponto; segurar e arrastar
/// percorre o gráfico; deslizar continua rolando a página.
///
/// É UIKit porque os gestos equivalentes do SwiftUI prendem a rolagem quando o toque começa em cima
/// do gráfico.
struct ChartTouchSurface: UIViewRepresentable {
    /// Posição do dedo; nulo quando a leitura termina.
    let inspect: (CGPoint?) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.accessibilityElementsHidden = true
        let hold = UILongPressGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.held(_:)))
        hold.minimumPressDuration = 0.25
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(
            UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:))))
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.inspect = inspect
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.cancelRelease()
    }

    func makeCoordinator() -> Coordinator { Coordinator(inspect: inspect) }

    final class Coordinator: NSObject {
        var inspect: (CGPoint?) -> Void
        private var release: Task<Void, Never>?

        init(inspect: @escaping (CGPoint?) -> Void) {
            self.inspect = inspect
        }

        @objc func held(_ recognizer: UILongPressGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed:
                cancelRelease()
                inspect(recognizer.location(in: recognizer.view))
            default:
                // O valor fica um instante na tela depois que o dedo sai.
                scheduleRelease(after: .seconds(1.6))
            }
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            inspect(recognizer.location(in: recognizer.view))
            scheduleRelease(after: .seconds(4))
        }

        func cancelRelease() {
            release?.cancel()
            release = nil
        }

        private func scheduleRelease(after delay: Duration) {
            cancelRelease()
            release = Task { [weak self] in
                guard (try? await Task.sleep(for: delay)) != nil else { return }
                self?.inspect(nil)
            }
        }
    }
}

extension View {
    /// Leitura por toque em um gráfico: entrega o valor do eixo horizontal sob o dedo.
    func chartInspection(_ inspect: @escaping (Double?) -> Void) -> some View {
        chartOverlay { chart in
            GeometryReader { geometry in
                ChartTouchSurface { location in
                    guard let location, let plot = chart.plotFrame else { return inspect(nil) }
                    inspect(chart.value(atX: location.x - geometry[plot].minX, as: Double.self))
                }
                .accessibilityHidden(true)
            }
        }
    }

    /// Os rótulos de um gráfico têm lugar fixo e param de crescer antes de se cortarem. Os mesmos
    /// valores, sem esse limite, estão em "Ver valores".
    func chartTextSize() -> some View { dynamicTypeSize(...DynamicTypeSize.xLarge) }

    /// Vibração leve a cada ponto novo; terminar a leitura não vibra.
    func inspectionFeedback<Point: Equatable>(_ point: Point?) -> some View {
        sensoryFeedback(trigger: point) { _, new in new == nil ? nil : .selection }
    }
}
