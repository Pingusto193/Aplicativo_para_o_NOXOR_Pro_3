# Roteiro

Os rótulos de situação são os do [AGENTS.md](AGENTS.md#rótulos-de-situação).

## Etapa 0 · Preparação — concluída

- [x] Ambiente e referências técnicas analisados, com licenças verificadas
- [x] Arquitetura, pacote modular e projeto Xcode
- [x] CI gratuito em Linux e macOS, com IPA sem assinatura

## Etapa 1 · Fundação visual — Testada em simulador

- [x] Sistema de design, temas escuro e claro
- [x] Cinco abas, mostrador de 24 horas, hipnograma e gráficos interativos
- [x] Modo demonstração com sete cenários, separado dos dados reais
- [x] Animações de abertura, entrada, espera, gráficos e conexão
- [ ] Ajustes finos depois do uso real

## Etapa 2 · Prova de conceito Bluetooth — Testada com dados sintéticos

- [x] Busca, conexão, exame GATT, permissões e máquina de estados
- [x] Fila de comandos, limites de tempo, pacotes fragmentados e registro técnico
- [x] Leitura segura da bateria, firmware e teste guiado
- [ ] **Bloqueada: executar o teste guiado com a NOXOR Pro 3** (depende de você)

## Etapa 3 · Extração das métricas — Testada com dados sintéticos

Cada linha só avança depois de comparada com o QWatch Pro na pulseira real.

- [x] Decodificadores: bateria, FC, passos, HRV, estresse, SpO₂, sono, FC ao vivo
- [ ] Validar na NOXOR: bateria → FC → passos → HRV → estresse → SpO₂ → sono

## Etapa 4 · Persistência e sincronização — Testada com dados sintéticos

- [x] SQLite com migrações, deduplicação, fusos e horário de verão
- [x] Sincronização incremental, histórico, exportação e exclusão
- [ ] Validar com uma semana de dados reais

## Etapa 5 · Interface funcional — Testada em simulador

- [x] Telas ligadas ao banco e à pulseira pela mesma fonte
- [x] Estados vazios, erros, permissões e pulseira fora de alcance
- [ ] Revisar com dados reais

## Etapa 6 · Validação física — Bloqueada, espera a pulseira

- [x] Instalar no iPhone pelo Sideloadly
- [ ] Teste guiado e comparação com o QWatch Pro
- [ ] Reconexão, sincronização após uma noite, bateria e estabilidade por 3 dias

## Etapa 7 · Versão 1.0 — Planejada

- [ ] Todas as métricas suportadas em **Validada com NOXOR Pro 3**
- [ ] Correções da validação física
- [ ] Nome e ícone definitivos

## Etapa 8 · Evolução futura — Planejada

Só depois da 1.0: app Saúde, widgets, treinos e musculação, correlação entre sono e desempenho, relatórios
semanais, cochilos e IA opcional com consentimento.
