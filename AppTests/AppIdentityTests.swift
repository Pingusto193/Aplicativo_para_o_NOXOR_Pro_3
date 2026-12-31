import Testing

@testable import BandApp

@Suite("Identidade do app")
struct AppIdentityTests {
    @Test("O nome vem da configuração, sem variáveis por resolver")
    func nameIsConfigured() {
        #expect(!AppIdentity.name.isEmpty)
        #expect(!AppIdentity.name.contains("$("))
        #expect(!AppIdentity.version.contains("$("))
    }
}
