#!/usr/bin/env bash
# Gera de novo os dados da prévia (web/dados) com o código do BandKit.
# Precisa de Swift instalado (Mac, ou Linux com libsqlite3-dev). No Windows não é preciso:
# os arquivos já vão junto com o projeto.
set -euo pipefail
cd "$(dirname "$0")"
swift run -c release previa-dados web/dados
