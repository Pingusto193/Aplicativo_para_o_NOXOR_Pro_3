import XCTest

/// Percurso curto pelas abas, gravado em vídeo pelo CI (parte "video"). Não tira fotos e não entra nas
/// outras partes: as esperas existem para que a gravação mostre as transições com calma.
final class VideoTests: DemoAppTestCase {
    func testPercurso() {
        demo()
        XCTAssertTrue(app.descendants(matching: .any)["mostrador"].firstMatch.waitForExistence(timeout: 15))
        pausa(2)
        app.swipeUp(velocity: .slow)
        pausa(1.5)
        app.swipeDown(velocity: .fast)
        pausa(1)
        for aba in ["Sono", "Saúde", "Atividade", "Perfil", "Hoje"] {
            app.tabBars.buttons[aba].tap()
            pausa(2)
        }
    }

    private func pausa(_ segundos: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(segundos))
    }
}
