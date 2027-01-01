import XCTest

/// Fotos das abas e das variações de tema, texto e cenário.
final class ScreenshotTests: DemoAppTestCase {
    // MARK: Abas

    func testHoje() {
        demo()
        XCTAssertTrue(app.descendants(matching: .any)["mostrador"].firstMatch.waitForExistence(timeout: 15))
        pages("1", opening: 4, "hoje", "hoje-recuperacao", "hoje-cartoes", "hoje-destaques")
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
        capture("32-saude-30-dias")
        tap("cartao-heart_rate")
        capture("33-detalhe-fc-30-dias", settle: 2.4)
        app.segmentedControls.buttons["Hoje"].firstMatch.tap()
        capture("34-detalhe-fc-hoje", settle: 2)
        app.swipeUp(velocity: .slow)
        capture("35-detalhe-fc-ficha")
    }

    func testAtividade() {
        demo(tab: "atividade")
        XCTAssertTrue(app.buttons["editar-meta"].waitForExistence(timeout: 15))
        // O cenário comum cumpre a meta: espera o papel picado cair.
        pages("4", opening: 6, "atividade", "atividade-evolucao", "atividade-fim")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.buttons["editar-meta"].tap()
        capture("43-metas")
    }

    // MARK: Variações

    func testTemaClaro() {
        demo("typicalDay", tab: "hoje", "--aparencia", "light")
        capture("70-claro-hoje", settle: 4)
        app.tabBars.buttons["Sono"].tap()
        capture("71-claro-sono", settle: 3)
        app.tabBars.buttons["Saúde"].tap()
        capture("72-claro-saude", settle: 3)
        app.tabBars.buttons["Atividade"].tap()
        capture("73-claro-atividade", settle: 6)
    }

    func testTextoGrande() {
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        demo("typicalDay", tab: "hoje", size[0], size[1])
        capture("80-grande-hoje", settle: 4)
        app.swipeUp(velocity: .slow)
        capture("81-grande-hoje-2")
        app.tabBars.buttons["Sono"].tap()
        capture("82-grande-sono", settle: 3)
        app.tabBars.buttons["Atividade"].tap()
        capture("83-grande-atividade", settle: 6)
        app.tabBars.buttons["Saúde"].tap()
        capture("84-grande-saude", settle: 3)
    }

    func testOutrosCenarios() {
        demo("bandDisconnected")
        capture("90-desconectada", settle: 4)
        demo("poorSleep", tab: "sono")
        capture("91-sono-ruim", settle: 3)
        demo("longHistory", tab: "sono")
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
        let year = app.segmentedControls.buttons["1 ano"].firstMatch
        if year.waitForExistence(timeout: 5), year.isHittable { year.tap() }
        capture("92-sono-1-ano", settle: 2)
    }
}
