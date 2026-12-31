# Prévia do app no navegador (Windows)

Esta prévia mostra as telas do app no navegador, com tamanho de iPhone, botões, gráficos e
dados fictícios. Quando um arquivo muda, a página recarrega sozinha. Não gera IPA e não
instala nada no iPhone.

**O que ela não faz:** não se conecta à pulseira e não testa o Bluetooth. Isso só acontece no iPhone.

## Uma vez só: instalar o Python

1. Abra https://www.python.org/downloads/ e baixe a versão mais nova.
2. Na primeira tela do instalador, marque **Add python.exe to PATH** e clique em **Install Now**.

## Toda vez: iniciar a prévia

1. Baixe o projeto: no GitHub, abra o branch `claude/eloquent-knuth-vh33un`, clique em **Code** e depois em
   **Download ZIP**. Ou use o link direto:
   https://github.com/Pingusto193/Aplicativo_para_o_NOXOR_Pro_3/archive/refs/heads/claude/eloquent-knuth-vh33un.zip
2. Extraia o ZIP em uma pasta fácil, por exemplo `Documentos`.
3. Abra a pasta extraída (`Aplicativo_para_o_NOXOR_Pro_3-claude-eloquent-knuth-vh33un`).
4. Clique na barra de endereço do Explorador de Arquivos, digite `cmd` e aperte Enter.
5. Na janela preta que abrir, digite e aperte Enter:

```bash
python tools/previa/servidor.py
```

6. No navegador (Chrome ou Edge), abra: **http://localhost:8000**

Para parar, feche a janela preta ou aperte Ctrl+C nela.

## Como as mudanças aparecem

- Ao salvar um arquivo em `tools/previa/web` (no VS Code, por exemplo), a página no navegador recarrega
  sozinha.
- As mudanças feitas aqui na nuvem chegam ao seu PC quando você baixa o projeto de novo (ZIP) ou faz
  `git pull` no branch. Depois disso, a página recarrega sozinha enquanto o servidor estiver aberto.

## Onde ficam as partes

- `web/index.html`, `web/estilo.css`, `web/app.js`: a tela, as cores e as abas.
- `web/dados/*.json`: os números de cada cenário. Eles vêm do código real do app (`Packages/BandKit`).
- `gerar_dados.sh`: gera os números de novo. Só precisa rodar se o código de análise mudar, e só no Mac
  ou no Linux com Swift.
- `servidor.py`: o servidor local. Não precisa mexer.

## Limite importante

A prévia é uma segunda versão da tela, feita para ver e testar mais rápido. Ela não é o app de verdade.
Antes de considerar uma tela pronta, ela precisa ser conferida no iPhone.
