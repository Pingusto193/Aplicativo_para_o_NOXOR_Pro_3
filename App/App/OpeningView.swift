import SwiftUI

/// Abertura: o mostrador se desenha, o nome aparece e a tela se abre por dentro dele. Tocar pula.
///
/// Dura o tempo de o app ler o banco de dados. Se ele ainda não estiver pronto, um cometa continua girando.
struct OpeningView: View {
    enum Curtain {
        case closed
        /// Saindo de cena: as telas de baixo já podem se animar.
        case rising
        case gone
    }

    /// O app já tem o que mostrar.
    let isReady: Bool
    @Binding var curtain: Curtain

    @State private var progress = 0.0
    @State private var showsName = false
    @State private var hasPlayed = false
    @State private var isLeaving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Palette.background
                .ignoresSafeArea()
                .opacity(isLeaving ? 0 : 1)
            VStack(spacing: Spacing.extraLarge) {
                DayMark(progress: progress, isWaiting: hasPlayed && !isReady)
                    .frame(width: 220, height: 220)
                    .scaleEffect(isLeaving && !reduceMotion ? 5 : 1)
                    .opacity(isLeaving ? 0 : 1)
                name
                    .offset(y: isLeaving && !reduceMotion ? 60 : 0)
                    .opacity(isLeaving ? 0 : 1)
            }
        }
        .contentShape(.rect)
        .onTapGesture { hasPlayed = true }
        .allowsHitTesting(curtain == .closed)
        .task { await play() }
        // A saída é decidida aqui, e não no fim de `play`: aquela tarefa enxerga o `isReady` de quando começou.
        .onChange(of: isReady && hasPlayed) { _, canLeave in if canLeave { leave() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Abrindo \(AppIdentity.name)")
        .accessibilityIdentifier("abertura")
    }

    /// As letras chegam uma a uma.
    private var name: some View {
        HStack(spacing: 1) {
            ForEach(Array(AppIdentity.name.enumerated()), id: \.offset) { index, letter in
                Text(String(letter))
                    .opacity(showsName ? 1 : 0)
                    .offset(y: showsName || reduceMotion ? 0 : 16)
                    .blur(radius: showsName || reduceMotion ? 0 : 6)
                    .animation(Motion.entrance.delay(Double(index) * 0.045), value: showsName)
            }
        }
        .font(.system(.largeTitle, weight: .semibold).width(.expanded))
        .foregroundStyle(Palette.text)
    }

    private func play() async {
        if reduceMotion {
            progress = 1
            showsName = true
            try? await Task.sleep(for: .milliseconds(600))
        } else {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(.timingCurve(0.4, 0, 0.15, 1, duration: 1.2)) { progress = 1 }
            try? await Task.sleep(for: .milliseconds(450))
            showsName = true
            try? await Task.sleep(for: .milliseconds(900))
        }
        hasPlayed = true
    }

    private func leave() {
        curtain = .rising
        withAnimation(.easeIn(duration: 0.42)) {
            isLeaving = true
        } completion: {
            curtain = .gone
        }
    }
}
