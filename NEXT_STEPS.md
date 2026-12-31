# Próximos passos

Em ordem. Execute o primeiro que estiver desbloqueado e atualize este arquivo ao terminar.

## Depende da pessoa

1. **Instalar o app no iPhone** ([guia](docs/INSTALLATION_IOS.md)). Bloqueia todo o resto da validação.
2. **Rodar o teste guiado** com a NOXOR Pro 3 ([guia](docs/DEVICE_COMPATIBILITY.md#como-testar-a-sua-pulseira))
   e enviar o **resumo técnico, sem medições**.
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

6. Revisar as fotos do CI depois de cada mudança de tela, inclusive as do iPhone pequeno (`se-…`). No commit `ee5d41f` a parte do iPhone pequeno ainda não rodou: o GitHub não conseguiu um Mac em quatro tentativas. Repetir essa parte quando houver Mac disponível e revisar as fotos.
7. Escolher o nome definitivo (`Config/App.xcconfig`).
8. Se a pessoa assinar o Apple Developer Program, configurar assinatura e TestFlight no CI com segredos do
   repositório. Só com autorização expressa.

## Não fazer antes da versão 1.0

Treinos e musculação, widgets, app Saúde, IA e cochilos. Ver a Etapa 8 do [ROADMAP.md](ROADMAP.md).
