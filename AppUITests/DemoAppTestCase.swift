import XCTest

/// Abre o app em modo demonstração e guarda as telas para revisão. As opções de inicialização estão
/// em App/App/LaunchOptions.swift e só existem na compilação de desenvolvimento.
@MainActor
class DemoAppTestCase: XCTestCase {
    private(set) var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
    }

    func launch(_ arguments: String..., extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments =
            ["--teste", "--agora", "2026-12-30T21:10:00-03:00", "-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR"]
            + arguments + extra
        app.launchEnvironment["TZ"] = "America/Sao_Paulo"
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
    }

    func demo(_ scenario: String = "typicalDay", tab: String = "hoje", _ extra: String...) {
        launch("--sem-boas-vindas", "--demonstracao", scenario, "--aba", tab, extra: extra)
        XCTAssertTrue(app.buttons["sair-demonstracao"].waitForExistence(timeout: 60), "A faixa de demonstração sumiu")
    }

    /// Espera as animações. Elas são curtas, mas acontecem em fila: bloco, gráfico, ondas.
    func wait(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    func capture(_ name: String, settle: TimeInterval = 1.8) {
        wait(settle)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func tap(_ identifier: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        guard element.waitForExistence(timeout: timeout) else {
            XCTFail("Não encontrei \(identifier)", file: file, line: line)
            return
        }
        for _ in 0..<6 where !element.isHittable { scrollOn() }
        element.tap()
    }

    /// Rola um pouco mais de meia tela. O dedo anda pela margem: em cima de um gráfico, o simulador do GitHub às
    /// vezes demora tanto que deslizar vira segurar, e a página fica onde estava.
    func scrollOn() {
        let margin = 0.02
        app.coordinate(withNormalizedOffset: CGVector(dx: margin, dy: 0.8)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: margin, dy: 0.21)),
            withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    /// A primeira foto espera mais: é a que tem a entrada da tela inteira.
    func pages(_ prefix: String, opening: TimeInterval = 3, _ names: String...) {
        for (index, name) in names.enumerated() {
            if index > 0 { scrollOn() }
            capture("\(prefix)\(index)-\(name)", settle: index == 0 ? opening : 1.8)
        }
    }
}
