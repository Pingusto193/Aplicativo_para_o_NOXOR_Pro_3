import XCTest

/// Percorre o app em modo demonstração e guarda as telas para revisão. As opções de inicialização
/// estão em App/App/LaunchOptions.swift e só existem na compilação de desenvolvimento.
@MainActor
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
    }

    private func launch(_ arguments: String..., extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments =
            ["--teste", "--agora", "2026-12-30T18:40:00-03:00", "-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR"]
            + arguments + extra
        app.launchEnvironment["TZ"] = "America/Sao_Paulo"
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
    }

    private func demo(_ scenario: String = "typicalDay", tab: String = "hoje", _ extra: String...) {
        launch("--sem-boas-vindas", "--demonstracao", scenario, "--aba", tab, extra: extra)
        XCTAssertTrue(app.buttons["sair-demonstracao"].waitForExistence(timeout: 30), "A faixa de demonstração sumiu")
    }

    private func capture(_ name: String, settle: TimeInterval = 0.8) {
        // Espera as animações de entrada antes de fotografar.
        RunLoop.current.run(until: Date().addingTimeInterval(settle))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tap(_ identifier: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        guard element.waitForExistence(timeout: timeout) else {
            XCTFail("Não encontrei \(identifier)", file: file, line: line)
            return
        }
        for _ in 0..<6 where !element.isHittable { app.swipeUp(velocity: .slow) }
        element.tap()
    }

    private func pages(_ prefix: String, _ names: String...) {
        for (index, name) in names.enumerated() {
            if index > 0 { app.swipeUp(velocity: .slow) }
            capture("\(prefix)\(index)-\(name)", settle: index == 0 ? 1.8 : 0.8)
        }
    }

    // MARK: Primeiro uso

    func testBoasVindas() {
        launch()
        XCTAssertTrue(app.buttons["comecar"].waitForExistence(timeout: 15))
        capture("00-boas-vindas", settle: 2.2)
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
        capture("06-depois-de-sincronizar", settle: 2)
    }

    // MARK: Abas

    func testHoje() {
        demo()
        XCTAssertTrue(app.descendants(matching: .any)["mostrador"].firstMatch.waitForExistence(timeout: 15))
        pages("1", "hoje", "hoje-recuperacao", "hoje-cartoes", "hoje-destaques")
    }

    func testSono() {
        demo(tab: "sono")
        XCTAssertTrue(app.descendants(matching: .any)["hipnograma"].firstMatch.waitForExistence(timeout: 15))
        pages("2", "sono", "sono-estagios", "sono-evolucao", "sono-regularidade")
    }

    func testSaude() {
        demo(tab: "saude")
        XCTAssertTrue(app.buttons["cartao-heart_rate"].waitForExistence(timeout: 15))
        pages("3", "saude", "saude-2")
        app.swipeDown(velocity: .fast)
        app.segmentedControls.buttons["30 dias"].firstMatch.tap()
        capture("32-saude-30-dias", settle: 1.2)
        tap("cartao-heart_rate")
        capture("33-detalhe-fc-30-dias", settle: 1.4)
        app.segmentedControls.buttons["Hoje"].firstMatch.tap()
        capture("34-detalhe-fc-hoje", settle: 1.4)
        app.swipeUp(velocity: .slow)
        capture("35-detalhe-fc-ficha")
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

    func testAtividade() {
        demo(tab: "atividade")
        XCTAssertTrue(app.buttons["editar-meta"].waitForExistence(timeout: 15))
        pages("4", "atividade", "atividade-evolucao", "atividade-fim")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.buttons["editar-meta"].tap()
        capture("43-metas")
    }

    // MARK: Perfil

    func testPerfil() {
        demo(tab: "perfil")
        capture("50-perfil", settle: 1.5)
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
        capture("62-registro", settle: 1.2)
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

    // MARK: Variações

    func testTemaClaro() {
        demo("typicalDay", tab: "hoje", "--aparencia", "light")
        capture("70-claro-hoje", settle: 2)
        app.tabBars.buttons["Sono"].tap()
        capture("71-claro-sono", settle: 1.4)
        app.tabBars.buttons["Saúde"].tap()
        capture("72-claro-saude", settle: 1.2)
        app.tabBars.buttons["Atividade"].tap()
        capture("73-claro-atividade", settle: 1.2)
    }

    func testTextoGrande() {
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        demo("typicalDay", tab: "hoje", size[0], size[1])
        capture("80-grande-hoje", settle: 2)
        app.swipeUp(velocity: .slow)
        capture("81-grande-hoje-2")
        app.tabBars.buttons["Sono"].tap()
        capture("82-grande-sono", settle: 1.4)
        app.tabBars.buttons["Atividade"].tap()
        capture("83-grande-atividade", settle: 1.2)
    }

    func testOutrosCenarios() {
        demo("bandDisconnected")
        capture("90-desconectada", settle: 2)
        demo("poorSleep", tab: "sono")
        capture("91-sono-ruim", settle: 1.6)
        demo("longHistory", tab: "sono")
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
        let year = app.segmentedControls.buttons["1 ano"].firstMatch
        if year.waitForExistence(timeout: 5), year.isHittable { year.tap() }
        capture("92-sono-1-ano", settle: 1.4)
    }

    /// Auditoria automática da Apple (contraste, texto cortado, área de toque, descrição) em cada
    /// aba. Os achados vão para o log do CI, para revisão: parte deles é falso positivo.
    func testAuditoriaDeAcessibilidade() throws {
        for tab in ["hoje", "sono", "saude", "atividade", "perfil"] {
            demo(tab: tab)
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            var count = 0
            try app.performAccessibilityAudit { issue in
                count += 1
                let element = issue.element.map { "\($0.elementType.rawValue) \"\($0.label)\" \($0.frame)" } ?? "?"
                print("AUDITORIA \(tab): \(issue.compactDescription) | \(element)")
                return true
            }
            print("AUDITORIA \(tab): \(count) achados")
        }
    }
}
