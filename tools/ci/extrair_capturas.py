#!/usr/bin/env python3
"""Recupera as capturas de tela impressas no log do CI.

Uso:
    gh api repos/DONO/REPO/actions/jobs/ID/logs > log.txt
    python3 tools/ci/extrair_capturas.py log.txt pasta-de-saida
"""

import base64
import pathlib
import re
import sys


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    output = pathlib.Path(sys.argv[2])
    output.mkdir(parents=True, exist_ok=True)
    name, chunks, count = None, [], 0
    for line in pathlib.Path(sys.argv[1]).read_text("utf-8", "replace").splitlines():
        match = re.search(r"(?:^|\s)@@(IMG|B64|END)(?: (.*))?$", line)
        if not match:
            continue
        kind, value = match.groups()
        if kind == "IMG":
            name, chunks = re.sub(r"[^\w.-]", "_", value or "sem-nome"), []
        elif kind == "B64" and name:
            chunks.append(value or "")
        elif kind == "END" and name:
            (output / f"{name}.jpg").write_bytes(base64.b64decode("".join(chunks)))
            count += 1
            name = None
    print(f"{count} capturas em {output}")


if __name__ == "__main__":
    main()
