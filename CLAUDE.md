# Claude Code

As instruções do projeto estão em [AGENTS.md](AGENTS.md), comuns a todos os agentes.

@AGENTS.md

## Específico do Claude Code

- Na nuvem não há Mac: compile as telas pelo CI e leia os logs com `gh api`. Os artefatos podem não ser
  acessíveis; as fotos das telas e o IPA também saem em texto no log (`docs/TESTING.md`, seção CI).
- Responda à pessoa em português, em linguagem simples e sem jargão. Ela tem um PC com Windows, um iPhone e
  a pulseira; não tem Mac.
- Quando precisar de uma ação física, diga exatamente o que tocar e o que observar.
