#!/usr/bin/env python3
"""Tira as fotos e os relatórios de um resultado de testes do Xcode e os nomeia como no teste.

Uso, no macOS: python3 tools/ci/exportar_capturas.py build/Testes.xcresult capturas [prefixo]
"""

import json
import os
import re
import subprocess
import sys
import tempfile


def main() -> int:
    result, output = sys.argv[1:3]
    prefix = sys.argv[3] if len(sys.argv) > 3 else ""
    if not os.path.exists(result):
        print(f"sem resultado em {result}")
        return 0
    os.makedirs(output, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(
            ["xcrun", "xcresulttool", "export", "attachments", "--path", result, "--output-path", folder],
            check=True)
        with open(os.path.join(folder, "manifest.json")) as file:
            manifest = json.load(file)
        count = 0
        for test in manifest:
            for item in test.get("attachments", []):
                source = os.path.join(folder, item["exportedFileName"])
                name = item.get("suggestedHumanReadableName", item["exportedFileName"])
                # O Xcode acrescenta "_0_<UUID>" ao nome escolhido no teste.
                name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}", "", name)
                # Quando um teste falha, o Xcode anexa textos próprios, com aspas e barras no nome.
                is_ours = name.endswith(".png") or re.fullmatch(r"auditoria-\w+\.txt", name)
                if os.path.exists(source) and is_ours:
                    os.replace(source, os.path.join(output, prefix + name))
                    count += 1
    print(f"{count} arquivos em {output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
