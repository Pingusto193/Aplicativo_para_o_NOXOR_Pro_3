// swift-tools-version: 6.0
import PackageDescription

// Ferramenta de desenvolvimento: gera os números das telas a partir do código real do BandKit
// (análises, painel e modo demonstração). Não faz parte do app e não entra no IPA.
let package = Package(
    name: "previa",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../../Packages/BandKit")
    ],
    targets: [
        .executableTarget(
            name: "previa-dados",
            dependencies: [.product(name: "BandKit", package: "BandKit")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
