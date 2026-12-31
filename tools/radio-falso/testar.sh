#!/usr/bin/env bash
# Compila o código real do rádio contra uma imitação do Core Bluetooth e o exercita no Linux.
#
# O simulador do iPhone não tem Bluetooth: sem isto, esse código rodaria pela primeira vez no
# aparelho da pessoa. Passar aqui não prova compatibilidade com nenhuma pulseira.
#
# Uso: tools/radio-falso/testar.sh [opções do "swift test"]
set -euo pipefail
cd "$(dirname "$0")/../.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir "$WORK/Tests"
cp -R Packages/BandKit/Package.swift Packages/BandKit/Sources "$WORK"
cp -R tools/radio-falso/CoreBluetooth "$WORK/Sources/CoreBluetooth"
cp -R tools/radio-falso/Testes "$WORK/Tests/RadioTests"

# A restauração de estado só existe no iOS; aqui ela também é exercitada.
sed -i 's/#if os(iOS)/#if true/' "$WORK"/Sources/BandBluetooth/CoreBluetooth/*.swift

cat >> "$WORK/Package.swift" <<'SWIFT'

package.targets.removeAll { $0.type == .test }
package.targets.first { $0.name == "BandBluetooth" }!.dependencies.append("CoreBluetooth")
package.targets.append(.target(name: "CoreBluetooth", swiftSettings: [.swiftLanguageMode(.v5)]))
package.targets.append(
    .testTarget(name: "RadioTests", dependencies: ["BandSync", "BandDemo", "CoreBluetooth"]))
SWIFT

swift test --package-path "$WORK" "$@"
