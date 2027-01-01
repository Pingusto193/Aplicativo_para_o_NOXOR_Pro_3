"""Recupera do log do CI o vídeo do percurso pelo app (parte "video").

Uso: extrair_video.py log.txt percurso.mp4
"""

import base64
import pathlib
import re
import sys


def main() -> None:
    text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
    # O log também repete o comando que imprime; lá o marcador vem depois de aspas, e não de um espaço.
    block = re.search(r"(?:^|\s)@@VIDEO \w+\s*$(.*?)\s@@END\s*$", text, re.MULTILINE | re.DOTALL)
    pieces = re.findall(r"(?:^|\s)@@B64 ([\w+/=]+)\s*$", block[1], re.MULTILINE) if block else []
    if not pieces:
        sys.exit("O log não tem vídeo.")
    data = base64.b64decode("".join(pieces))
    pathlib.Path(sys.argv[2]).write_bytes(data)
    print(f"{sys.argv[2]}: {len(data)} bytes")


if __name__ == "__main__":
    main()
