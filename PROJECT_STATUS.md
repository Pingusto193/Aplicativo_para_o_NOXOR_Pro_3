# Situação do projeto

Atualizado em 01/01/2027 · versão 0.1.0

## Resumo

| | |
| --- | --- |
| Etapa atual | 6 · Validação física, **à espera da pulseira** |
| Compila para iPhone | sim (IPA sem assinatura gerado pelo GitHub) |
| Funciona no simulador | sim, com dados demonstrativos |
| Instalado em iPhone físico | sim, pelo Sideloadly: o app do commit `ee5d41f` instala e abre. A versão com animações ainda não |
| Testado com a NOXOR Pro 3 | **ainda não** |

## Por função

| Função | Situação |
| --- | --- |
| Decodificadores: bateria, FC, HRV, estresse, SpO₂, sono, passos, FC ao vivo | Testada com dados sintéticos e com capturas reais de outras pulseiras (H59, HK50) |
| Trava de comandos | Testada com dados sintéticos |
| Busca, conexão, identificação, reconexão, segundo plano | Testada com dados sintéticos: o código do rádio roda contra uma imitação do Core Bluetooth, nunca com um rádio de verdade |
| Sincronização incremental, deduplicação, fusos | Testada com dados sintéticos |
| Banco, migração, exportação, exclusão | Testada com dados sintéticos |
| Regularidade, recuperação, comparações, destaques | Testada com dados sintéticos |
| Telas, temas, texto grande, demonstração, teste guiado | Testada em simulador |
| Animações de abertura, entrada, espera, gráficos e conexão | Testada em simulador |
| Prévia das telas no navegador, para o desenvolvimento | Testada com dados sintéticos |
| Qualquer função com a NOXOR Pro 3 | Bloqueada: precisa do aparelho |

## Testes executados

| Teste | Resultado |
| --- | --- |
| Pacote em Linux, Swift 6.3 | 219 testes, todos passaram |
| Código do rádio contra a imitação do Core Bluetooth | 22 testes e 160 sequências de imprevistos sorteados, todos passaram |
| App no simulador, iPhone 17 Pro | 32 testes, todos passaram nos commits `a0beefb`, `999b10d` e `7c9e5fc`; 56 fotos e um vídeo do percurso, revisados |
| App no simulador, iPhone SE | 5 testes, todos passaram nos commits `a0beefb`, `999b10d` e `7c9e5fc`; 21 fotos revisadas |
| Memória e corridas de dados (AddressSanitizer e ThreadSanitizer) | os 219 testes do pacote e os 22 do rádio, sem nenhum aviso |
| Compilação para iPhone (Xcode 26.6) | passou |
| Conteúdo do IPA | arm64, iOS 17, permissão de Bluetooth e segundo plano presentes; nenhuma função de rede |
| Paleta: daltonismo e contraste | passou nos dois temas |
| Prévia no navegador | 16 conferências: cenários, cores, toques, teclado, movimento e janelas; todas passaram |

O iPhone da pessoa tem o IPA do commit `ee5d41f`. O IPA com as animações foi entregue em 01/01/2027: é o do commit
`999b10d`, em que o app é idêntico ao de `a0beefb`. Depois dele só mudou o brilho do alto, que agora também aparece
em Perfil e nas outras telas em lista (`7c9e5fc`, ainda não entregue).

## O que não foi testado

- Bluetooth real: o simulador não tem rádio.
- Suavidade das animações: o simulador do GitHub é lento e pula quadros. Só um iPhone mostra.
- Restauração em segundo plano pelo iOS.
- Consumo de bateria e uso por vários dias.

## Limitações conhecidas

- O app não fica conectado 24 horas: o iOS decide quando ele roda em segundo plano. A pulseira guarda cerca
  de 7 dias, e cada conexão traz o que falta.
- Sem Apple Developer Program, é preciso reinstalar a cada 7 dias. Os dados são mantidos.
- A página oficial da NOXOR Pro 3 não pôde ser consultada no ambiente de desenvolvimento.
- A prévia do navegador é uma segunda versão das telas: cada mudança visual precisa entrar nela e no app.
- Treinos, pressão arterial e cochilos não são lidos ([por quê](docs/BLE_PROTOCOL.md#desconhecido-ou-não-implementado)).
