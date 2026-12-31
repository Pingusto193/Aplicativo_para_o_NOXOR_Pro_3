"""Recupera do log do CI o app compilado, sem assinatura.

Uso: extrair_ipa.py log.txt BandApp-sem-assinatura.ipa

Serve para entregar o arquivo à pessoa a partir de um ambiente que lê os logs, mas não os artefatos.
"""

import base64
import hashlib
import pathlib
import re
import sys


def main() -> None:
    log, output = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    text = log.read_text(encoding="utf-8", errors="replace")
    # Cada linha do log começa com o horário. O log também repete o comando que imprime, entre aspas.
    expected = "".join(re.findall(r"(?:^|\s)@@SHA ([0-9a-f]{64})\s*$", text, re.MULTILINE)[:1])
    data = base64.b64decode("".join(re.findall(r"(?:^|\s)@@IPA ([\w+/=]+)\s*$", text, re.MULTILINE)))
    if not data or hashlib.sha256(data).hexdigest() != expected:
        sys.exit("O arquivo no log está incompleto ou não existe.")
    output.write_bytes(data)
    print(f"{output}: {len(data)} bytes, conferido")


if __name__ == "__main__":
    main()
