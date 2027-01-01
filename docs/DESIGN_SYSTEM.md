# Sistema de design

Tudo em `App/DesignSystem/`. Nenhuma tela define cor, raio ou fonte próprios.

## Ideia

O app mostra **um dia inteiro como um relógio de 24 horas**. O mostrador da tela Hoje é a assinatura
visual: meia-noite no alto, sono no anel externo, passos nas hastes e batimentos na linha interna. O resto
é silencioso para que ele apareça.

Base grafite, com um brilho discreto da cor de destaque no alto de cada tela, textos quentes, títulos em SF Pro de largura expandida, números na largura normal. Tema
escuro por padrão; claro e "igual ao iPhone" disponíveis.

## Cores

Definidas em `Palette.swift`. Cada assunto tem uma cor, sempre com símbolo e nome ao lado.

| Assunto | Escuro | Claro | Símbolo |
| --- | --- | --- | --- |
| Sono | `#9292F1` | `#5167C4` | `moon.fill` |
| Coração | `#DF576C` | `#C4312A` | `heart.fill` |
| HRV | `#2CB4A3` | `#04785C` | `waveform.path.ecg` |
| Atividade | `#CB9142` | `#C78328` | `figure.walk` |
| Estresse | `#A562B0` | `#7F398A` | `gauge.with.dots.needle.33percent` |
| SpO₂ | `#43AAD9` | `#3691BA` | `lungs.fill` |

Foram calculadas, não escolhidas a olho: separação mínima ΔE 8 para daltonismo entre vizinhas, ΔE 15 para
visão comum e contraste de 3:1 com o cartão, nos dois temas. Os estágios do sono são uma escala ordenada
de um só matiz, do claro (REM) ao escuro (profundo); acordado é neutro.

Verde, âmbar e vermelho de situação são reservados a estados (`positive`, `caution`, `critical`) e nunca
aparecem sem símbolo e texto. Todo texto tem contraste de 4,5:1 ou mais, conferido em
`AppTests/PaletteTests.swift`.

## Medidas

| | |
| --- | --- |
| Espaços | 4, 8, 12, 16, 20, 28; margem da tela 18 |
| Raios | cartão 22, elementos internos 14 |
| Movimento | sete ritmos, na seção [Movimento](#movimento) |

## Gráficos

- Um eixo por gráfico. Dois assuntos de escalas diferentes viram dois gráficos.
- Barras de até 24 pt com 4 pt de raio só na ponta; linhas de 2 pt; grade de 1 pt.
- Meta e média são linhas tracejadas, com nome e número na legenda embaixo do gráfico.
- No eixo vertical, no máximo quatro marcas, redondas na unidade escrita: horas cheias, nunca 200 minutos.
  Use `ValueAxis`, não a escolha automática do gráfico.
- Cada dia, semana ou mês ocupa um espaço igual, mesmo pela metade (`SeriesBucket.slot`). "1 ano" são 12
  meses do calendário, contando o atual.
- O toque não lê o que ainda não aconteceu, e zero sem registro aparece como "–".
- Tocar, ou segurar e arrastar, mostra o valor em uma leitura fixa acima do gráfico, sem mover o layout.
  Deslizar rola a página, mesmo começando em cima do gráfico. O gesto é um só, em `ChartTouch.swift`.
- Todo gráfico tem **Ver valores**, que abre a tabela.
- Lacuna é lacuna: nada é interpolado.
- Texto nunca usa a cor da série.

## Movimento

Tudo sai de `App/DesignSystem/Motion/`. Nenhuma tela define duração ou mola própria.

| Ritmo | Duração | Uso |
| --- | --- | --- |
| `gentle` | 0,25 s | trocas de cor, símbolo e seleção |
| `press` | mola de 0,3 s | resposta ao dedo |
| `standard` | mola de 0,42 s | o que muda de lugar ou de tamanho |
| `entrance` | mola de 0,6 s | blocos que entram na tela |
| `grow` | mola de 0,75 s | barras, pontos e anéis que crescem |
| `draw` | 1,1 s | linhas que se traçam |
| `sweep` | 1,4 s | ponteiro do mostrador |

- **Repetição só enquanto algo acontece:** carregar, buscar, sincronizar ou medir. Em repouso a tela fica
  parada e não gasta bateria.
- Os blocos entram um depois do outro, de cima para baixo, e de novo a cada visita à aba. Os gráficos se
  desenham e os números giram quando o bloco chega (`reveal()`, `Drawing`, `RollingText`).
- **Nenhuma medição depende de uma animação para aparecer.** Se algo falhar, o bloco surge pronto.
- Durante uma leitura aparece o molde do que vem, sem números nem formas que pareçam medições. Ele fica pelo
  menos 0,4 s, para não virar uma piscada.
- Festa só com motivo: o papel picado cai uma vez, quando a meta do dia é cumprida.

## Acessibilidade

- Texto dinâmico em toda a interface. Rótulos dentro dos gráficos param de crescer em "muito grande", para
  não se cortarem; os mesmos valores estão em **Ver valores**.
- VoiceOver: cartões lidos como uma frase; o mostrador é ajustável por deslizes de hora em hora.
- Com Reduzir Movimento, tudo aparece no estado final ou com uma transição curta. Só o sinal de espera
  continua girando, para não parecer travado.
- Nada depende só da cor.

## Escrita

Português simples, voz ativa, sem alarmismo. Erros dizem o que aconteceu e o próximo passo. Variações usam
"subiu" e "caiu", sem julgar. Nunca um percentual de saúde inventado. "pulseira", não "dispositivo", exceto
quando ainda não se sabe o que é.
