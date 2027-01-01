import XCTest

/// Caminhos completos: o que a pessoa faz do começo ao fim.
final class FlowTests: DemoAppTestCase {
    // MARK: Primeiro uso

    /// A abertura animada sai sozinha e deixa a tela de baixo pronta para o toque.
    func testAbertura() {
        launch("--abertura")
        XCTAssertTrue(app.buttons["comecar"].waitForExistence(timeout: 30), "A abertura não terminou")
        XCTAssertTrue(
            app.descendants(matching: .any)["abertura"].firstMatch.waitForNonExistence(timeout: 10),
            "A abertura continuou na frente da tela")
        app.buttons["comecar"].tap()
        XCTAssertTrue(app.buttons["conectar-pulseira"].waitForExistence(timeout: 10))
    }

    /// Na demonstração, os dados ficam prontos no meio da abertura: é outro caminho até a saída.
    func testAberturaComDemonstracao() {
        demo("typicalDay", tab: "hoje", "--abertura")
        XCTAssertTrue(
            app.descendants(matching: .any)["abertura"].firstMatch.waitForNonExistence(timeout: 30),
            "A abertura continuou na frente da tela")
    }

    func testBoasVindas() {
        launch()
        XCTAssertTrue(app.buttons["comecar"].waitForExistence(timeout: 15))
        capture("00-boas-vindas", settle: 3)
        app.buttons["comecar"].tap()
        XCTAssertTrue(app.buttons["conectar-pulseira"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["sair-demonstracao"].exists, "Dados reais não podem mostrar a faixa")
        capture("01-primeiro-uso")
        app.buttons["conectar-pulseira"].tap()
        XCTAssertTrue(app.buttons["buscar"].waitForExistence(timeout: 10))
        capture("02-antes-de-buscar")
    }

    func testConexaoSimulada() {
        demo("noData")
        tap("conectar-pulseira")
        tap("buscar")
        let band = app.descendants(matching: .any)["dispositivo-Pulseira simulada"].firstMatch
        XCTAssertTrue(band.waitForExistence(timeout: 15), "A pulseira simulada não apareceu na busca")
        capture("03-busca")
        band.tap()
        XCTAssertTrue(app.buttons["concluir-conexao"].waitForExistence(timeout: 60), "A conexão não terminou")
        capture("04-conectada")
        app.swipeUp(velocity: .slow)
        capture("05-relogio")
        tap("acertar-relogio")
        tap("concluir-conexao")
        XCTAssertTrue(app.descendants(matching: .any)["mostrador"].firstMatch.waitForExistence(timeout: 15))
        capture("06-depois-de-sincronizar", settle: 4)
    }

    // MARK: Uso

    /// Deslizar sobre um gráfico rola a página; segurar e arrastar lê o gráfico, sem rolar.
    func testToqueNosGraficos() {
        for (tab, chart) in [("hoje", "mostrador"), ("sono", "hipnograma"), ("atividade", "passos-por-hora")] {
            demo(tab: tab)
            let element = app.descendants(matching: .any)[chart].firstMatch
            XCTAssertTrue(element.waitForExistence(timeout: 15), "Não encontrei \(chart)")
            wait(4)

            let top = element.frame.minY
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.2)).press(
                forDuration: 0.6,
                thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.55)))
            capture("14-toque-\(chart)", settle: 0.2)
            XCTAssertEqual(element.frame.minY, top, accuracy: 2, "Segurar e arrastar rolou a página em \(tab)")

            element.swipeUp()
            wait(1)
            XCTAssertLessThan(element.frame.minY, top - 30, "A página não rolou a partir de \(chart)")
        }
    }

    func testMedicaoAoVivo() {
        demo(tab: "saude")
        tap("medir-agora")
        tap("iniciar-medicao")
        XCTAssertTrue(app.buttons["parar-medicao"].waitForExistence(timeout: 10))
        capture("36-ao-vivo", settle: 4)
        app.buttons["parar-medicao"].tap()
        XCTAssertTrue(app.buttons["iniciar-medicao"].waitForExistence(timeout: 10))
        capture("37-ao-vivo-fim")
    }

    func testPerfil() {
        demo(tab: "perfil")
        capture("50-perfil", settle: 2)
        for (identifier, name) in [
            ("pulseira", "51-pulseira"), ("qualidade", "52-qualidade"), ("exportar", "53-exportar"),
            ("privacidade", "54-privacidade"), ("demonstracao", "55-demonstracao"), ("sobre", "56-sobre"),
        ] {
            tap(identifier)
            capture(name)
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    func testExportacao() {
        demo(tab: "perfil")
        tap("exportar")
        tap("gerar-arquivo")
        XCTAssertTrue(app.buttons["compartilhar-arquivo"].waitForExistence(timeout: 30), "O arquivo não foi gerado")
    }

    func testDiagnostico() {
        demo(tab: "perfil")
        tap("diagnostico-perfil")
        capture("60-diagnostico")
        tap("servicos")
        capture("61-servicos")
        app.navigationBars.buttons.firstMatch.tap()
        tap("registro")
        capture("62-registro")
        app.navigationBars.buttons.firstMatch.tap()
        app.swipeDown(velocity: .fast)
        tap("abrir-teste")
        capture("63-teste-antes")
        tap("comecar-teste")
        capture("64-teste-durante", settle: 1)
        XCTAssertTrue(
            app.staticTexts["Compartilhar relatório"].waitForExistence(timeout: 90), "O teste guiado não terminou")
        capture("65-teste-resultado")
        app.swipeUp(velocity: .slow)
        capture("66-teste-etapas")
    }
}
