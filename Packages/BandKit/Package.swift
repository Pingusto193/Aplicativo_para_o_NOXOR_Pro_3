// swift-tools-version: 6.0
import PackageDescription

// Os módulos têm nomes neutros de propósito: o nome comercial do app é configurável
// (Config/App.xcconfig) e não aparece em lugar nenhum do código.

// Nas plataformas Apple o SQLite vem do SDK (`import SQLite3`). No Linux, usado apenas para
// rodar os testes sem um Mac, ele vem do pacote libsqlite3-dev do sistema.
#if os(Linux)
let sqliteDependency: [Target.Dependency] = ["CSQLite"]
#else
let sqliteDependency: [Target.Dependency] = []
#endif

var targets: [Target] = [
    // Modelos de domínio, tempo civil, procedência e qualidade. Não depende de nada.
    .target(name: "BandCore"),

    // Codificação e decodificação do protocolo das pulseiras. Sem Bluetooth, sem disco.
    .target(name: "BandProtocol", dependencies: ["BandCore"]),

    // Transporte BLE: máquina de estados, fila de comandos, diagnóstico, Core Bluetooth.
    .target(name: "BandBluetooth", dependencies: ["BandCore", "BandProtocol"]),

    // Banco local SQLite: migrações, deduplicação, consultas, exportação e exclusão.
    .target(name: "BandPersistence", dependencies: ["BandCore"] + sqliteDependency),

    // Estatística local, tendências, regularidade e arquitetura do indicador de recuperação.
    .target(name: "BandAnalytics", dependencies: ["BandCore"]),

    // Monta, a partir do banco e das análises, exatamente o que cada tela mostra.
    .target(name: "BandDashboard", dependencies: ["BandCore", "BandPersistence", "BandAnalytics"]),

    // Sincronização incremental pulseira → banco e fontes de dados do app.
    .target(
        name: "BandSync",
        dependencies: ["BandCore", "BandProtocol", "BandBluetooth", "BandPersistence"]
    ),

    // Modo demonstração: dados fictícios, sempre em banco separado, e pulseira simulada.
    .target(
        name: "BandDemo",
        dependencies: ["BandCore", "BandProtocol", "BandBluetooth", "BandPersistence", "BandSync"]
    ),

    .testTarget(name: "BandCoreTests", dependencies: ["BandCore"]),
    .testTarget(name: "BandProtocolTests", dependencies: ["BandProtocol"]),
    .testTarget(name: "BandBluetoothTests", dependencies: ["BandBluetooth", "BandDemo"]),
    .testTarget(name: "BandPersistenceTests", dependencies: ["BandPersistence"]),
    .testTarget(name: "BandAnalyticsTests", dependencies: ["BandAnalytics"]),
    .testTarget(name: "BandDashboardTests", dependencies: ["BandDashboard", "BandDemo"]),
    .testTarget(name: "BandSyncTests", dependencies: ["BandSync", "BandDemo"]),
    .testTarget(name: "BandDemoTests", dependencies: ["BandDemo", "BandAnalytics"]),
]

#if os(Linux)
targets.append(
    .systemLibrary(
        name: "CSQLite",
        pkgConfig: "sqlite3",
        providers: [.apt(["libsqlite3-dev"])]
    )
)
#endif

let package = Package(
    name: "BandKit",
    defaultLocalization: "pt-BR",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(
            name: "BandKit",
            targets: [
                "BandCore", "BandProtocol", "BandBluetooth", "BandPersistence",
                "BandAnalytics", "BandDashboard", "BandSync", "BandDemo",
            ]
        )
    ],
    targets: targets
)
