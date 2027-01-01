import XCTest

/// Percurso pelas animações, gravado em vídeo pelo CI (parte "video"). Não tira fotos e não entra nas outras
/// partes: as esperas existem para que a gravação mostre cada movimento até o fim.
final class VideoTests: DemoAppTestCase {
    func testTelas() {
        demo("typicalDay", tab: "hoje", "--abertura")
        wait(6)
        app.swipeUp(velocity: .slow)
        wait(2)
        app.swipeUp(velocity: .slow)
        wait(2.5)
        app.swipeUp(velocity: .slow)
        wait(2)

        open("Sono")
        let nights = app.descendants(matching: .any)["faixa-noites"].firstMatch.buttons
        nights.element(boundBy: max(0, nights.count - 3)).tap()
        wait(2.5)
        app.swipeUp(velocity: .slow)
        wait(2)
        app.swipeUp(velocity: .slow)
        wait(2)

        open("Saúde")
        tap("cartao-heart_rate")
        wait(3)
        app.segmentedControls.buttons["Hoje"].firstMatch.tap()
        wait(2.5)
        app.navigationBars.buttons.firstMatch.tap()
        wait(1.5)
        tap("medir-agora")
        wait(1)
        tap("iniciar-medicao")
        wait(9)
        tap("parar-medicao")
        wait(1)
        app.navigationBars.buttons["Fechar"].firstMatch.tap()

        open("Atividade")
        wait(2.5)
        open("Perfil")
    }

    func testConexao() {
        demo("noData")
        wait(2)
        tap("conectar-pulseira")
        wait(1.5)
        tap("buscar")
        let band = app.descendants(matching: .any)["dispositivo-Pulseira simulada"].firstMatch
        XCTAssertTrue(band.waitForExistence(timeout: 15), "A pulseira simulada não apareceu na busca")
        wait(2)
        band.tap()
        XCTAssertTrue(app.buttons["concluir-conexao"].waitForExistence(timeout: 60), "A conexão não terminou")
        wait(2.5)
        tap("concluir-conexao")
        wait(5)
    }

    private func open(_ tab: String) {
        app.tabBars.buttons[tab].tap()
        wait(3.5)
    }
}
