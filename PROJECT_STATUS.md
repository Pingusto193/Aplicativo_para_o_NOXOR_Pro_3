# Situação do projeto

Atualizado em 31/12/2026 · versão 0.1.0

## Resumo

| | |
| --- | --- |
| Etapa atual | 6 · Validação física, **aguardando a pessoa** |
| Compila para iPhone | sim (IPA sem assinatura gerado pelo GitHub) |
| Funciona no simulador | sim, com dados demonstrativos |
| Instalado em iPhone físico | ainda não |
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
| Qualquer função com a NOXOR Pro 3 | Bloqueada: precisa do aparelho |

## Testes executados

| Teste | Resultado |
| --- | --- |
| Pacote em Linux, Swift 6.3 | 219 testes, todos passaram |
| Código do rádio contra a imitação do Core Bluetooth | 22 testes e 160 sequências de imprevistos sorteados, todos passaram |
| App no simulador, iPhone 17 Pro | 25 testes, todos passaram no commit `ee5d41f`; 56 fotos geradas e comparadas com as da versão anterior |
| App no simulador, iPhone SE | 5 testes, todos passaram no commit `e8a5721`; no commit `ee5d41f` a parte não rodou (o GitHub não conseguiu um Mac em quatro tentativas) |
| Memória e corridas de dados (AddressSanitizer e ThreadSanitizer) | os 219 testes do pacote e os 22 do rádio, sem nenhum aviso |
| Compilação para iPhone (Xcode 26.6) | passou |
| Conteúdo do IPA | arm64, iOS 17, permissão de Bluetooth e segundo plano presentes; nenhuma função de rede |
| Paleta: daltonismo e contraste | passou nos dois temas |

O IPA entregue é o do commit `ee5d41f`, o último que mudou o app. Nesse commit, a parte de testes do iPhone pequeno ainda não rodou: o GitHub não conseguiu um computador Mac para ela.

## O que não foi testado

- Bluetooth real: o simulador não tem rádio.
- Instalação pelo Sideloadly.
- Restauração em segundo plano pelo iOS.
- Consumo de bateria e uso por vários dias.

## Limitações conhecidas

- O app não fica conectado 24 horas: o iOS decide quando ele roda em segundo plano. A pulseira guarda cerca
  de 7 dias, e cada conexão traz o que falta.
- Sem Apple Developer Program, é preciso reinstalar a cada 7 dias. Os dados são mantidos.
- A página oficial da NOXOR Pro 3 não pôde ser consultada no ambiente de desenvolvimento.
- Treinos, pressão arterial e cochilos não são lidos ([por quê](docs/BLE_PROTOCOL.md#desconhecido-ou-não-implementado)).
