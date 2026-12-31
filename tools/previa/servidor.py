#!/usr/bin/env python3
"""Servidor local da prévia do app no navegador, com recarregamento automático.

Uso (no Windows, dentro da pasta do projeto):
    python tools/previa/servidor.py

Depois abra no navegador: http://localhost:8000

Quando um arquivo da pasta tools/previa/web muda, a página recarrega sozinha.
Usa só a biblioteca padrão do Python: não precisa instalar nada.
"""

import hashlib
import http.server
import sys
from pathlib import Path

PASTA_WEB = Path(__file__).resolve().parent / "web"
PORTA = int(sys.argv[1]) if len(sys.argv) > 1 else 8000


def versao_dos_arquivos() -> str:
    """Muda sempre que um arquivo da prévia é criado, alterado ou apagado."""
    marca = hashlib.sha1()
    for arquivo in sorted(PASTA_WEB.rglob("*")):
        if arquivo.is_file():
            info = arquivo.stat()
            marca.update(f"{arquivo.relative_to(PASTA_WEB)}:{info.st_mtime_ns}:{info.st_size}".encode())
    return marca.hexdigest()


class Pagina(http.server.SimpleHTTPRequestHandler):
    # O Windows pode associar .js e .css a tipos errados; força os tipos corretos.
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".js": "text/javascript; charset=utf-8",
        ".css": "text/css; charset=utf-8",
        ".json": "application/json; charset=utf-8",
        ".html": "text/html; charset=utf-8",
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(PASTA_WEB), **kwargs)

    def do_GET(self):
        if self.path.split("?")[0] == "/__versao":
            corpo = versao_dos_arquivos().encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(corpo)))
            self.end_headers()
            self.wfile.write(corpo)
            return
        super().do_GET()

    def end_headers(self):
        # Sem cache: o navegador sempre pega a versão atual do arquivo.
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, formato, *args):
        # Só mostra erros no terminal; cada toque na tela geraria uma linha.
        if args and str(args[1]).startswith(("4", "5")):
            super().log_message(formato, *args)


def main() -> None:
    if not PASTA_WEB.is_dir():
        sys.exit(f"Pasta não encontrada: {PASTA_WEB}")
    # Só o próprio computador acessa a prévia.
    servidor = http.server.ThreadingHTTPServer(("127.0.0.1", PORTA), Pagina)
    print(f"Prévia no ar: http://localhost:{PORTA}")
    print("Para parar, feche esta janela ou aperte Ctrl+C.")
    try:
        servidor.serve_forever()
    except KeyboardInterrupt:
        print("\nPrévia encerrada.")
    finally:
        servidor.server_close()


if __name__ == "__main__":
    main()
