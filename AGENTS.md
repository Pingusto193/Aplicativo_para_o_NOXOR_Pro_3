# Instruções para agentes

Leia isto antes de qualquer mudança. Vale para Claude Code, Codex e outros.

## Se a pessoa disser só "Continue."

1. Leia `HANDOFF.md`, `PROJECT_STATUS.md` e `NEXT_STEPS.md`.
2. Rode `git status` e os testes do pacote para confirmar o ponto de partida.
3. Execute o primeiro item desbloqueado de `NEXT_STEPS.md`.
4. Ao terminar, atualize os documentos e faça um commit.

Não recomece o projeto, não troque a arquitetura sem motivo registrado em `docs/DECISIONS.md` e não peça
para a pessoa repetir contexto.

## O projeto em três frases

App nativo de iPhone que lê uma pulseira NOXOR Pro 3 direto por Bluetooth, para uso pessoal, sem servidor.
A lógica fica em `Packages/BandKit` e roda em Linux; as telas ficam em `App/` e só compilam em macOS. A
compatibilidade com a pulseira **ainda não foi confirmada** em um aparelho físico.

## Comandos

```bash
swift test --package-path Packages/BandKit
```

```bash
tools/radio-falso/testar.sh
```

```bash
xcodebuild test -project BandApp.xcodeproj -scheme BandApp -destination "platform=iOS Simulator,name=iPhone 17 Pro"
```

```bash
node tools/previa/conferir.mjs
```

O segundo roda o código do Core Bluetooth contra uma imitação; use-o sempre que mexer no rádio ou em
`BandController`. O terceiro precisa de Mac: sem ele, envie para o GitHub e leia o CI. Um novo envio cancela a
execução em andamento da mesma branch. Ao mexer em atores ou tarefas, rode também
`tools/verificar-memoria.sh`. O quarto confere a prévia do navegador. Detalhes em `docs/TESTING.md`.

## Regras que não se negociam

- **Nenhum comando novo para a pulseira sem fonte.** Nunca restauração de fábrica, reinício, firmware ou
  transferência de arquivos. Toda escrita passa por `QCRequest` e `QCWriteGuard`.
- **Nada de dados inventados no modo real.** Sem medição, a tela diz que não há.
- **Demonstração e dados reais nunca se misturam**, nem no banco, nem na tela, nem na exportação.
- **Não declare compatibilidade ou validação sem evidência.** Simulador não valida Bluetooth.
- **O repositório é público.** Nada de medições reais, credenciais, identificador de equipe Apple ou
  relatórios completos.
- **Sem gastos, contas ou credenciais** sem autorização explícita da pessoa.
- **Sem serviços externos** nem código de rede no app.
- **Licenças:** OpenH59, bandinha e colmi-docs não têm licença; Gadgetbridge é AGPL. Use fatos, nunca código.

## Convenções

- Textos da interface, comentários e documentos em português do Brasil; identificadores em inglês.
- Comentários explicam o porquê, não o quê.
- Arquivos pequenos, com uma responsabilidade. Sem dependências externas.
- Swift 6; app em `MainActor` por padrão. Marque `nonisolated` só o que o SwiftUI chama fora dele.
- Cores, espaços e fontes vêm de `App/DesignSystem`. Gráfico novo segue `docs/DESIGN_SYSTEM.md`.
- O nome do app vem de `AppIdentity`, nunca escrito no código.
- Animação nova usa `App/DesignSystem/Motion` e segue a seção Movimento de `docs/DESIGN_SYSTEM.md`.
- Mudança visual entra no app e na prévia (`tools/previa/web`), para a pessoa ver antes de instalar.
- Migração publicada não se edita: acrescente outra.
- Comportamento novo no pacote vem com teste. Prefira amostras sintéticas.

## Rótulos de situação

Planejada · Em desenvolvimento · Implementada · Testada com dados sintéticos · Testada em simulador ·
Validada em iPhone físico · Validada com NOXOR Pro 3 · Bloqueada

Use o mais alto que tiver evidência. Os dois de validação física dependem da pessoa.

## Ao terminar uma etapa

Atualize `PROJECT_STATUS.md`, `NEXT_STEPS.md`, `HANDOFF.md`, `CHANGELOG.md` e, se for o caso, `ROADMAP.md` e
`docs/DECISIONS.md`. Registre os testes executados e os que não foram possíveis. Depois, commit e envio.
