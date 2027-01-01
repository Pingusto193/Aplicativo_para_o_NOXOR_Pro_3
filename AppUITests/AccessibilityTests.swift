import XCTest

final class AccessibilityTests: DemoAppTestCase {
    /// Auditoria automática da Apple (contraste, texto cortado, área de toque, descrição) em cada
    /// aba. Os achados saem em texto junto das fotos, para revisão: parte deles é falso positivo.
    func testAuditoriaDeAcessibilidade() throws {
        for tab in ["hoje", "sono", "saude", "atividade", "perfil"] {
            demo(tab: tab)
            wait(tab == "atividade" ? 6 : 4)
            var findings: [String] = []
            try audit { issue in
                let element = issue.element.map { "\"\($0.label)\" \($0.frame)" } ?? "elemento desconhecido"
                findings.append("\(tab): \(issue.compactDescription) | \(element)")
                return true
            }
            let report = XCTAttachment(string: (["\(tab): \(findings.count) achados"] + findings).joined(separator: "\n"))
            report.name = "auditoria-\(tab)"
            report.lifetime = .keepAlways
            add(report)
        }
    }

    /// A auditoria tem um prazo próprio e o estoura quando a máquina do GitHub está ocupada (erro -56).
    /// Isso não diz nada sobre a tela: só esse erro ganha uma segunda tentativa.
    private func audit(_ handle: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool) throws {
        do {
            try app.performAccessibilityAudit(for: .all, handle)
        } catch let error as NSError
            where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            wait(15)
            try app.performAccessibilityAudit(for: .all, handle)
        }
    }
}
