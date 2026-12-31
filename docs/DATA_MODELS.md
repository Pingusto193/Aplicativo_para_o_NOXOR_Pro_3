# Modelos de dados

## Procedência

Todo registro diz de onde veio, e o app nunca mistura procedências sem mostrar isso.

| Código | Significado |
| --- | --- |
| `device_history` | baixado do histórico da pulseira |
| `device_live` | medido sob demanda com o app aberto |
| `derived` | calculado pelo app; não é gravado, é refeito a partir das medições |
| `demo` | fictício; só existe em um banco separado, na memória |

O banco real recusa registros `demo`, e o da demonstração recusa os reais (`HealthStore.Kind`).

## Indicadores

A mesma ficha aparece no app em **Perfil › Qualidade das medições** (`MetricCatalog.swift`). Situação
hoje: todos **testados com dados sintéticos**; nenhum validado com a NOXOR Pro 3.

| Indicador | Unidade | Procedência | Coleta | Decodificação | Limitações |
| --- | --- | --- | --- | --- | --- |
| Frequência cardíaca | bpm | histórico | grade de 5 min; mede no intervalo configurado na pulseira | `15` | sensor óptico; movimento e folga atrapalham |
| FC ao vivo | bpm | ao vivo | contínua, até 2 min | `69` tipo 1 | precisa do braço parado |
| FC de repouso | bpm | calculada | uma por dia | percentil 10 da FC durante o sono, com 6 medições ou mais (sem sono, entre 0h e 6h) | não é um exame clínico |
| HRV | ms | histórico | grade de 30 min | `39` | não se sabe se é RMSSD ou SDNN |
| SpO₂ | % | histórico | mínima e máxima por hora | `BC 2A` | não diagnostica apneia nem hipóxia |
| Estresse | 0–100 | histórico | grade de 30 min | `37` | índice proprietário, sem fórmula publicada |
| Estágios do sono | min | histórico | por noite, em blocos | `BC 27` | estimados por movimento e pulso |
| Regularidade do sono | ± min | calculada | a cada noite | desvio-padrão dos horários em 14 dias, com 5 noites ou mais | só conta noites com a pulseira |
| Passos | passos | histórico | 15 min ou 1 h | `43` | movimento do pulso altera a contagem |
| Distância | m | histórico | igual aos passos | `43` | estimada pelos passos, sem GPS |
| Calorias ativas | kcal | histórico | igual aos passos | `43` | fórmula do fabricante |
| Horas em movimento | h | calculada | uma por dia | horas com 250 passos ou mais | não reconhece exercício sem passos |
| Bateria | % | pulseira | a cada conexão | `03` | valor inteiro, sem autonomia |
| Firmware e hardware | texto | pulseira | a cada conexão | `180A` | o app só lê |

Não disponíveis: histórico de treinos (sem formato conhecido), pressão arterial (não é uma medição real),
cochilos (mapa de estágios desconhecido).

## Qualidade

Valores fora da faixa fisiológica plausível são guardados e marcados (`quality = 1`), mas ficam fora de
médias e gráficos. Faixas: FC 30–220, HRV 1–250, SpO₂ 70–100, estresse 1–100. São limites de sanidade do
sinal, não limites clínicos.

## Banco local

SQLite em `Application Support/Medicoes/medicoes.sqlite`. A versão fica em `PRAGMA user_version`.
**Nunca edite uma migração publicada**: acrescente outra em `Migrations.swift`.

| Tabela | Chave | Conteúdo |
| --- | --- | --- |
| `metric_sample` | grandeza, dia, segundo, procedência | FC, HRV, SpO₂, estresse |
| `activity_interval` | dia, segundo, procedência | passos, metros, kcal por intervalo |
| `daily_total` | dia, procedência | total informado pela pulseira para hoje |
| `sleep_session` / `sleep_segment` | sessão / posição | noites e estágios |
| `battery_reading` | instante | histórico de bateria |
| `band` | identificador do iOS | nome, hardware, firmware |
| `sync_run` / `sync_item` | sessão / categoria | histórico de sincronizações |
| `day_state` | categoria, dia | até onde cada categoria já foi baixada |
| `meta` | chave | uso interno |

### Datas, fusos e horário de verão

A pulseira só conhece o próprio relógio, sem fuso. Cada registro guarda:

- `day` (AAAAMMDD) e `second` (desde a meia-noite) **no relógio local da medição**: é a chave de
  deduplicação;
- `start` (instante absoluto) e `utc_offset`: usados em cálculos de duração e na exportação.

Sincronizar de novo o mesmo dia, mesmo em outro fuso, atualiza a linha em vez de criar outra, e preserva
o instante da primeira leitura.

### Sincronização incremental

Baixa no máximo 7 dias. Um dia passado é considerado definitivo 3 horas depois de terminar, se veio
completo; dias definitivos não são pedidos de novo. Uma categoria que falha não impede as outras.

## Agregações

| Período | Um ponto por |
| --- | --- |
| até 31 dias | dia |
| até 120 dias | semana (segunda a domingo) |
| acima | mês |

- Dias sem dados ficam vazios; nada é interpolado.
- Em períodos de vários dias, a média não conta o dia de hoje, que está em andamento.
- A comparação entre períodos exige dados em 40% dos dias de cada um. Diferenças menores que 3% são mostradas
  como estáveis. O destaque semanal de passos na aba Hoje só aparece acima de 15%.

## Exportação

| Formato | Conteúdo |
| --- | --- |
| CSV | `tipo;dia;inicio;duracao_segundos;valor;minimo;maximo;unidade;procedencia;qualidade`, com `;`, vírgula decimal e BOM para o Excel em português |
| JSON | `band-health-export` versão 1, com a estrutura completa |

Nenhum dos dois contém o identificador Bluetooth da pulseira. Na demonstração o arquivo começa com
`DEMONSTRACAO-` e cada linha traz `demo`.
