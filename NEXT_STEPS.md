# Próximos passos

Em ordem. Execute o primeiro que estiver desbloqueado e atualize este arquivo ao terminar.

## Depende da pessoa

1. **Instalar a versão com animações** por cima da atual ([guia](docs/INSTALLATION_IOS.md#3-instale)) e dizer se o
   movimento é suave. O simulador do GitHub não mostra isso.
2. **Quando a pulseira chegar, rodar o teste guiado** com ela
   ([guia](docs/DEVICE_COMPATIBILITY.md#como-testar-a-sua-pulseira)) e enviar o **resumo técnico, sem medições**.
   - Alternativa sem instalar: o [teste rápido](docs/DEVICE_COMPATIBILITY.md#teste-rápido-sem-o-app-opcional).

## Quando o resumo técnico chegar

3. Registrar o teste em `docs/DEVICE_COMPATIBILITY.md`.
4. Conforme o resultado:
   - **Compatível:** comparar com o QWatch Pro uma métrica por vez, nesta ordem: bateria, FC, passos, HRV,
     estresse, SpO₂, sono. Promover cada uma no roteiro e em `MetricCatalog`.
   - **Parcial (sem sono e SpO₂):** pedir que a pessoa ligue "Abrir sessão" e repita o teste.
   - **Serviços iguais, respostas diferentes:** criar amostras sintéticas a partir do registro, ajustar os
     coletores com testes e só então gerar outra versão.
   - **Outro protocolo:** procurar os UUIDs do relatório nas fontes de `docs/BLE_PROTOCOL.md` e propor um
     novo `BandDriver`. Não enviar comandos por tentativa.
5. Conferir a escala da HRV e do estresse e o formato do primeiro quadro (`dayEcho` ou `plain`).

## Pode ser feito a qualquer momento

6. Fazer os ajustes visuais que a pessoa pedir: no app, na prévia (`tools/previa/web`) e na página do Claude. A
   receita está no [HANDOFF.md](HANDOFF.md#mostrar-o-andamento-à-pessoa).
7. Revisar as fotos do CI depois de cada mudança de tela, inclusive as do iPhone pequeno (`se-…`), e o vídeo.
8. Escolher o nome definitivo (`Config/App.xcconfig`).
9. Se a pessoa assinar o Apple Developer Program, configurar assinatura e TestFlight no CI com segredos do
   repositório. Só com autorização expressa.

## Não fazer antes da versão 1.0

Treinos e musculação, widgets, app Saúde, IA e cochilos. Ver a Etapa 8 do [ROADMAP.md](ROADMAP.md).
