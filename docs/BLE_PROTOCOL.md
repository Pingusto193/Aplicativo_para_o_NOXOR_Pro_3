# Protocolo Bluetooth

Este documento descreve o protocolo que o app sabe falar: o da família "QC Wireless", usado pelas
pulseiras e anéis que funcionam com o QWatch Pro e o QRing.

> **Nada aqui foi confirmado em uma NOXOR Pro 3.** O formato foi obtido de projetos abertos e de
> capturas de pulseiras da mesma família (H59 e HK50). A confirmação depende do
> [teste guiado](DEVICE_COMPATIBILITY.md#como-testar-a-sua-pulseira) na sua pulseira.

## Nível de evidência

| Nível | Significado |
| --- | --- |
| **A** | Quadro real de uma pulseira irmã decodificado pelos nossos testes |
| **B** | Duas ou mais fontes independentes concordam; sem captura nos nossos testes |
| **C** | Uma única fonte, ou fontes que divergem |

## Serviços e características (GATT)

| Papel | UUID | Uso | Evidência |
| --- | --- | --- | --- |
| Canal de comandos | `6E40FFF0-B5A3-F393-E0A9-E50E24DCCA9E` | serviço | B |
| ↳ envio | `6E400002-B5A3-F393-E0A9-E50E24DCCA9E` | escrever, com ou sem resposta | B |
| ↳ respostas | `6E400003-B5A3-F393-E0A9-E50E24DCCA9E` | notificar | B |
| Canal detalhado | `DE5BF728-D711-4E47-AF26-65E3012A5DC7` | serviço | B |
| ↳ envio | `DE5BF72A-D711-4E47-AF26-65E3012A5DC7` | escrever | B |
| ↳ respostas | `DE5BF729-D711-4E47-AF26-65E3012A5DC7` | notificar | B |
| Informações | `180A` (`2A26` firmware, `2A27` hardware, `2A28` software, `2A29` fabricante) | ler | padrão Bluetooth |
| Tencent | `FEE7` | aparece em algumas pulseiras; uso desconhecido, não acessado | C |

Atenção: apesar do prefixo parecido, `6E40FFF0…` **não** é o serviço Nordic UART (`6E400001…`).

As características de envio declaram os dois modos. O app escreve **sem confirmação**, como todos os
projetos consultados que comprovadamente falam com a família, e só usa a escrita com confirmação se for a
única oferecida.

A pulseira aceita **uma conexão por vez**. Com o QWatch Pro conectado, ela costuma parar de se
anunciar.

## Quadro de comando (16 bytes)

```text
byte 0       comando (o bit 0x80 ligado na resposta significa erro ou "não suportado")
bytes 1–14   conteúdo, completado com zeros
byte 15      soma dos bytes 0 a 14, módulo 256
```

Exemplo, pedido de bateria:

```text
03 00 00 00 00 00 00 00 00 00 00 00 00 00 00 03
```

Resposta com 64% sem carregar: `03 40 00 … 43`.

## Quadro detalhado (tamanho variável)

```text
byte 0       0xBC
byte 1       tipo
bytes 2–3    tamanho do corpo, u16 little-endian
bytes 4–5    CRC-16/MODBUS do corpo, u16 little-endian (corpo vazio: FF FF)
bytes 6…     corpo
```

As respostas chegam fragmentadas em várias notificações. `QCBulkAssembler` remonta os pedaços,
confere o CRC, descarta lixo antes do `0xBC` e recusa tamanhos absurdos.

## Comandos usados

Todos são construídos em `QCRequest.swift`. Não há como enviar bytes arbitrários.

### Somente leitura

| Comando | Pedido | Resposta | Evidência |
| --- | --- | --- | --- |
| `03` bateria | vazio | `[1]` nível 0–100, `[2]` carregando | B |
| `15` FC do dia | meia-noite local como u32 LE, escrita como se fosse UTC | vários quadros, ver abaixo | A |
| `37` estresse | `[dias atrás]` | posições de 30 min | A |
| `39` HRV | `[dias atrás]` | posições de 30 min, em ms | A |
| `43` atividade | `[dias atrás] 0F 00 5F 01` | um quadro por intervalo | A |
| `48` totais de hoje | vazio | passos, passos correndo, milésimos de kcal, metros (u24 BE) | B |
| `16` FC automática | `01` = ler | `[2]` ligada, `[3]` intervalo em minutos | A |
| `2C` `36` `38` SpO₂, estresse e HRV automáticos | `01` = ler | `[2]` ligada | B |
| `BC 27` sono | corpo `FF` (todas as noites) | ver abaixo | B |
| `BC 2A` SpO₂ | corpo `FF` (todos os dias) | blocos de 49 bytes | B |

### Medição temporária

| Comando | Conteúdo | Observação | Evidência |
| --- | --- | --- | --- |
| `69` iniciar | `[tipo] 01` | tipo 1 FC, 3 SpO₂, 8 estresse; o app usa só a FC | A |
| `6A` encerrar | `[tipo] 00 00` | enviado sempre, inclusive após falha | B |

### Ação passageira

| Comando | Conteúdo | Efeito | Evidência |
| --- | --- | --- | --- |
| `50` localizar | `55 AA` | vibra | C (HK50) |

### Configuração: só com autorização na tela

| Comando | Conteúdo | Efeito | Evidência |
| --- | --- | --- | --- |
| `01` acertar relógio | ano, mês, dia, hora, minuto, segundo em BCD (hora local) e idioma `01` | grava a hora; responde com o mapa de recursos | A (resposta) |
| `BC 4A` + `BC 30` abrir sessão | `01 01 00 FF FE` + apelido em UTF-16 LE | só se sono e SpO₂ não responderem sem isso; envia o apelido neutro `app` | C |

Mapa de recursos na resposta de `01` (posições contadas a partir do byte 1): `[0]=1` temperatura;
`[3]` bit 1 SpO₂, bit 2 pressão; `[8]=1` sono detalhado; `[13]` bit 4 estresse, bit 5 HRV.

## Formatos em detalhe

### Frequência cardíaca (`15`)

- Quadro 0: `[2]` quantidade de quadros contando este, `[3]` intervalo em minutos.
- Quadro 1: `[2…5]` meia-noite do dia (u32 LE) e 9 valores.
- Seguintes: 13 valores. Zero significa "sem medição". `[1] = FF` significa "sem dados".

Os valores são posicionados pelo número do quadro, não pela ordem de chegada. Um quadro perdido vira
uma lacuna e não desloca o resto do dia.

### Estresse (`37`) e HRV (`39`)

Quadro 0 igual ao da FC. As fontes divergem sobre o primeiro byte do quadro 1:

- `dayEcho` (Gadgetbridge): repete o dia pedido; o quadro 1 tem 12 valores.
- `plain` (OpenH59): já é o valor de 0h; o quadro 1 tem 13 valores.

O app descobre o formato sem adivinhar: na primeira leitura de cada conexão pede **ontem** (`01`). Se
o byte voltar `01`, é eco. Sem essa evidência, usa `dayEcho`, que alinha as capturas reais da H59 às
horas cheias.

### Atividade (`43`)

- Cabeçalho: `[1] = F0`, `[2]` quantidade, `[3] = 1` quando as calorias vêm em centésimos de kcal.
- Registro: `[1–3]` data em BCD, `[4]` posição de 15 min (0–95), `[5]` índice, `[6]` total,
  `[7–8]` calorias, `[9–10]` passos, `[11–12]` metros (todos u16 LE).

Na captura da H59 todos os registros começam em hora cheia, ou seja, somam uma hora. Se todos
seguirem esse padrão o app trata cada um como 60 min; caso contrário, 15 min.

### SpO₂ (`BC 2A`)

Blocos de 49 bytes: `[dias atrás]` e 24 pares `(mínima, máxima)`, um por hora. `0,0` significa sem
medição. O valor central mostrado é o ponto médio do par; mínima e máxima ficam guardadas.

### Sono (`BC 27`)

`[noites]`, e para cada noite `[dias atrás][bytes seguintes][início u16][fim u16][(estágio, minutos)…]`.

- Início e fim em minutos desde a meia-noite. Início maior que o fim: adormeceu no dia anterior.
- Estágios: 2 leve, 3 profundo, 4 REM, 5 acordado. Código desconhecido não vira estágio, mas o tempo
  dele é contado e aparece no diagnóstico.

### FC ao vivo (`69`)

`[1]` tipo, `[2]` situação (0 medindo, 1 fora do pulso), `[3]` bpm, `[6–7]` intervalo entre batimentos
em ms (u16 LE). Alguns firmwares mandam o bpm zerado; nesse caso o app calcula a mediana dos últimos
8 intervalos, a partir de 3. Sem intervalos válidos, não mostra número.

### Avisos espontâneos (`73`)

`01` FC nova, `03` SpO₂ nova, `04` atividade nova, `0C` bateria (`[2]` nível, `[3]` carregando),
`12` atividade ao vivo (passos, milésimos de kcal e metros, u24 BE). O app usa a bateria e, nos demais,
agenda uma sincronização.

## O que o app faz ao conectar

1. Descobre serviços e características e lê as informações `180A`.
2. Confere a estrutura. Sem o canal de comandos, para aqui: **nenhum comando é enviado** a um aparelho
   desconhecido.
3. Liga as notificações e pede a bateria. Só uma resposta válida confirma a família.
4. Com autorização, acerta o relógio.
5. Sincroniza: bateria, FC, atividade, HRV, estresse, SpO₂, sono.

Um pedido por vez, com limite de tempo. A bateria, primeira pergunta da conexão, tem uma segunda tentativa.
Uma categoria que não responde fica para a próxima sincronização e não impede as outras.

## Comandos proibidos

Não existem no código, e `QCWriteGuard` bloqueia qualquer byte fora da lista permitida antes de cada
escrita, inclusive a variante "gravar" de comandos que o app só usa para ler.

| Comando | Motivo |
| --- | --- |
| `FF` | restauração de fábrica |
| `08` | desligar ou reiniciar |
| `0F`, `BC 03` e transferências `BC 31`–`33` | firmware e arquivos |
| `02`, `0A`, `21`, `25`, `72` | câmera, preferências, metas, lembrete de sedentarismo e mensagens: mudam a pulseira |
| `16`/`2C`/`36`/`38` com `02` | mudariam a medição automática |
| Qualquer outro | função desconhecida |

Se a medição automática estiver desligada, ligue-a no QWatch Pro. O app só informa a situação.

## Fontes que divergem

| Assunto | Divergência | Decisão |
| --- | --- | --- |
| Sessão no canal detalhado | OpenH59 e bandinha dizem ser obrigatória; o OpenHK50 leu sem ela | tenta sem; só pede autorização se falhar |
| Calorias do `43` | milésimos ou centésimos de kcal | o cabeçalho informa (`[3]`) |
| Primeiro byte de `37`/`39` | eco do dia ou valor de 0h | deduzido da resposta |
| Escala de HRV e estresse | a documentação do fabricante cita "valor ÷ 10" em telas antigas; os projetos que leram pulseiras reais usam o valor direto | valor direto, porque dividir daria uma HRV implausível (4 ms); **conferir com o QWatch Pro** |
| HRV de hoje | pode responder `39 FF` durante o dia | tratado como "sem dados", não como erro |

## Desconhecido ou não implementado

- Pressão arterial (`14`): não respondeu nas pulseiras estudadas, e a curva do QWatch Pro é sintética.
  Não será exibida.
- Cochilos (`BC 3E`): o mapa de estágios não é conhecido.
- Temperatura, ciclo menstrual, treinos e mostradores: fora do escopo.
- Fórmula da HRV (RMSSD ou SDNN) e do índice de estresse: não publicadas.

## Fontes

[OpenH59](https://github.com/LudovicoPiccolo/OpenH59) ·
[h59-band-application](https://github.com/krishnakrsingh/h59-band-application) ·
[OpenHK50](https://github.com/Adventnl/OpenHK50) ·
[bandinha](https://github.com/guidojacoo/bandinha) ·
[qring](https://github.com/qlam-ai/qring) ·
[colmi-docs](https://github.com/Puxtril/colmi-docs) ·
[colmi_r02_client](https://github.com/tahnok/colmi_r02_client) ·
[Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge).
Licenças e forma de uso em [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).
