#!/bin/bash
# Roda os testes do pacote procurando erros de memória e corridas de dados. Só em Linux.
#
# Uso: tools/verificar-memoria.sh [pasta de compilação]
#
# Vai suíte por suíte: todas juntas, elas ocupam tanto a máquina que os prazos curtos dos próprios testes
# estouram.
set -uo pipefail
cd "$(dirname "$0")/../Packages/BandKit" || exit 1
build="${1:-$PWD/.build}"

for kind in address thread; do
    swift build --build-tests --scratch-path "$build/$kind" --sanitize=$kind || exit 1
done

# Roda uma suíte e só mostra os detalhes do que falhar.
check() {
    local kind=$1 suite=$2 log
    log=$(mktemp)
    if "$build/$kind/debug/BandKitPackageTests.xctest" --testing-library swift-testing \
        --filter "\.$suite/" > "$log" 2>&1; then
        echo "✔ $suite: $(grep -oE 'with [0-9]+ tests?' "$log" | tail -1)"
    else
        echo "✘ $suite"
        grep -E "✘|↳|Sanitizer|^ +#[0-9]+ |No matching" "$log" | cut -c1-300 | head -60
        return 1
    fi
}
export -f check
export build
# Tarefas que ainda esperam quando o programa termina não são vazamento.
export ASAN_OPTIONS=detect_leaks=0

check_all() {
    grep -rhoE "(struct|class) [A-Za-z]+Tests\b" Tests | awk '{ print $2 }' | sort -u |
        xargs -P "$(nproc)" -I{} bash -c "check $1 {}"
}

echo "== Erros de memória"
check_all address || failed=1

echo "== Corridas de dados"
check_all thread || failed=1

exit "${failed:-0}"
