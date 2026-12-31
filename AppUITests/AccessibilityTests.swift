import XCTest

final class AccessibilityTests: DemoAppTestCase {
    /// Auditoria automática da Apple (contraste, texto cortado, área de toque, descrição) em cada
    /// aba. Os achados saem em texto junto das fotos, para revisão: parte deles é falso positivo.
    func testAuditoriaDeAcessibilidade() throws {
        for tab in ["hoje", "sono", "saude", "atividade", "perfil"] {
            demo(tab: tab)
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            var findings: [String] = []
            try app.performAccessibilityAudit { issue in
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
}
