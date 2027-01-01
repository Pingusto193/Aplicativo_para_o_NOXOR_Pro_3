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
        for _ in 0..<6 where !element.isHittable { app.swipeUp(velocity: .slow) }
        element.tap()
    }

    /// A primeira foto espera mais: é a que tem a entrada da tela inteira.
    func pages(_ prefix: String, opening: TimeInterval = 3, _ names: String...) {
        for (index, name) in names.enumerated() {
            if index > 0 { app.swipeUp(velocity: .slow) }
            capture("\(prefix)\(index)-\(name)", settle: index == 0 ? opening : 1.8)
        }
    }
}
