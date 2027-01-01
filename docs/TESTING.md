# Testes

## O que cada nível prova

| Nível | Onde roda | Prova | Não prova |
| --- | --- | --- | --- |
| Pacote | Linux e macOS | protocolo, banco, sincronização, análises, estados, pulseira simulada | telas, rádio |
| Rádio | Linux | o código que usa o Core Bluetooth, contra uma imitação dele: conexão, quedas, restauração | o rádio e a pulseira de verdade |
| App | simulador do iPhone | inicialização, separação da demonstração, contraste, preferências | rádio |
| Interface | simulador do iPhone | navegação, conexão simulada, teste guiado; gera as fotos das telas | rádio |
| Prévia | navegador | a cópia das telas usada para ver o visual no Windows | o app |
| IPA | macOS | compila para iPhone real | que funciona no aparelho |
| **Físico** | iPhone + pulseira | comunicação real | – |

**Verde no GitHub não significa que a pulseira funciona.** Só o nível físico prova isso, e ele ainda não
foi feito. Os resultados vão para
[DEVICE_COMPATIBILITY.md](DEVICE_COMPATIBILITY.md#registro-de-testes-físicos).

## Rodar

No Linux ou no macOS, a partir da raiz:

```bash
swift test --package-path Packages/BandKit
```

No Linux são necessários o Swift 6.3 (a versão do CI) e o `libsqlite3-dev`. No Windows, use o contêiner oficial:

```bash
docker run --rm -v "${PWD}:/app" -w /app swift:6.3-noble bash -c "apt-get update -q && apt-get install -yq libsqlite3-dev && swift test --package-path Packages/BandKit"
```

O código do rádio, no Linux ou no mesmo contêiner:

```bash
tools/radio-falso/testar.sh
```

Os testes do pacote de novo, agora à procura de memória lida fora do lugar e de duas tarefas mexendo no mesmo
dado ao mesmo tempo. Vão suíte por suíte: juntos, ficam tão lentos que os prazos dos próprios testes vencem. Só
no Linux; no contêiner, acrescente `--security-opt seccomp=unconfined`:

```bash
tools/verificar-memoria.sh
```

O código do rádio aceita a mesma busca: `tools/radio-falso/testar.sh --sanitize=thread`.

A prévia do navegador, com Python 3, Node e Playwright. Leva cerca de um minuto:

```bash
node tools/previa/conferir.mjs
```

No macOS, para o app inteiro (troque o simulador se precisar):

```bash
xcodebuild test -project BandApp.xcodeproj -scheme BandApp -destination "platform=iOS Simulator,name=iPhone 17 Pro"
```

## CI

`.github/workflows/ci.yml` roda a cada envio que mude mais do que documentos e a prévia: pacote, memória e rádio
no Linux, app no simulador e IPA sem assinatura. Usa só executores gratuitos e nenhum segredo. O simulador roda em
quatro partes paralelas:

| Parte | Aparelho | Testes |
| --- | --- | --- |
| `fluxos` | iPhone 17 Pro | os do app, os caminhos completos e tudo o que não estiver nas outras |
| `telas` | iPhone 17 Pro | fotos das abas e variações; auditoria de acessibilidade |
| `tela-pequena` | iPhone SE | as abas na menor tela aceita |
| `video` | iPhone 17 Pro | um percurso pelo app, gravado em vídeo |

As fotos das telas saem nos artefatos `capturas-…` e também em texto no log, para quem só tem acesso aos
logs:

```bash
gh api repos/Pingusto193/Aplicativo_para_o_NOXOR_Pro_3/actions/jobs/ID_DO_JOB/logs > log.txt
```

```bash
python3 tools/ci/extrair_capturas.py log.txt capturas
```

O vídeo sai do log da parte `video`. O simulador do GitHub é lento e pula quadros: ele mostra que a animação
acontece, mas não se ela é suave.

```bash
python3 tools/ci/extrair_video.py log.txt percurso.mp4
```

O app compilado também sai em texto, no log do job "IPA sem assinatura". Dá para entregá-lo direto à pessoa:

```bash
python3 tools/ci/extrair_ipa.py log.txt BandApp-sem-assinatura.ipa
```

A etapa "Passos lentos dos testes" lista cada espera de mais de 5 segundos e os programas que usavam o
processador. Se for o `BandApp`, mostra também onde ele estava ocupado: é defeito do app, mesmo com o teste
verde. Se for outro programa, foi só o simulador.

## Imitação do Core Bluetooth

O simulador do iPhone não tem Bluetooth. Para o código do rádio não rodar pela primeira vez no aparelho,
`tools/radio-falso` compila os arquivos reais de `BandBluetooth/CoreBluetooth` contra uma imitação mínima do
framework da Apple e os exercita junto com o controlador, a sincronização e o banco. Nada disso entra no app.

Um dos testes sorteia imprevistos: pulseira longe, muda ou que troca os serviços, Bluetooth desligado, a
pessoa desconectando no meio. No fim, o app precisa voltar a sincronizar. Depois de mexer na conexão, rode
muito mais sequências do que as 12 do CI (cada uma leva pouco mais de 1 segundo):

```bash
SEMENTES=1-200 tools/radio-falso/testar.sh --filter randomTrouble
```

A imitação só tem o que o app usa. Se passar a usar outra função do Core Bluetooth, acrescente-a em
`tools/radio-falso/CoreBluetooth`, com o comportamento descrito na documentação da Apple.

## Amostras reais

`RealCaptures.swift` tem quadros de uma H59 e de uma HK50 publicados sob licença MIT. São a melhor
evidência disponível de que os decodificadores entendem a família. **Não são da NOXOR.**

Para acrescentar amostras da NOXOR Pro 3:

1. Rode o teste guiado e compartilhe o relatório completo **só com você**.
2. Escolha os quadros úteis e troque os valores de saúde por outros inventados, recalculando a verificação.
3. Nunca envie ao repositório o relatório original: ele traz as suas medições.

## Opções de inicialização dos testes de interface

Existem só na compilação de desenvolvimento (`LaunchOptions.swift`).

| Opção | Efeito |
| --- | --- |
| `--teste` | preferências descartáveis e banco real só na memória |
| `--sem-boas-vindas` | pula a primeira tela |
| `--abertura` | mostra a abertura animada, que `--teste` pula |
| `--demonstracao typicalDay` | abre em um cenário (`poorSleep`, `goodRecovery`, `lowActivity`, `longHistory`, `noData`, `bandDisconnected`) |
| `--aba sono` | abre em uma aba (`hoje`, `sono`, `saude`, `atividade`, `perfil`) |
| `--agora 2026-12-30T18:40:00-03:00` | fixa o relógio |
| `--aparencia light` | força o tema (`dark`, `light`, `system`) |

## Roteiro de validação física (Etapa 6)

1. Instalar o app ([INSTALLATION_IOS.md](INSTALLATION_IOS.md)).
2. Rodar o teste guiado e guardar o resumo técnico.
3. Sincronizar e comparar com o QWatch Pro: bateria, passos, FC, HRV, SpO₂, estresse e sono.
4. Afastar-se 20 m, voltar e conferir se reconecta sozinho.
5. Desconectar pelo app e conferir se ele não insiste.
6. Dormir com a pulseira e sincronizar pela manhã.
7. Sincronizar duas vezes seguidas e conferir se os totais não mudam.
8. Usar por 3 dias, observando a bateria da pulseira e do iPhone.
