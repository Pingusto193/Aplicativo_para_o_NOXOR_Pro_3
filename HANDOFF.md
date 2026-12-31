# Passagem de contexto

Para quem continua o trabalho, pessoa ou agente. Leia depois do [AGENTS.md](AGENTS.md).

## Onde paramos

Software completo até onde dá para ir sem o aparelho. O app compila para iPhone, os testes passam e as
telas foram revisadas no simulador com dados demonstrativos. **Falta a única prova que importa: conversar
com uma NOXOR Pro 3 de verdade.** Isso depende de a pessoa instalar o app e rodar o teste guiado.

Em 31/12/2026 o IPA do commit `ee5d41f` foi entregue à pessoa na conversa. O próximo passo é dela: ver
[NEXT_STEPS.md](NEXT_STEPS.md).

## O que é fato e o que é hipótese

| Fato | Evidência |
| --- | --- |
| Os decodificadores entendem quadros reais de uma H59 e de uma HK50 | `RealCaptures.swift` |
| O fluxo inteiro funciona com uma pulseira simulada | `BandControllerTests`, `DemoTests` |
| O código do rádio lida com quedas, restauração e serviços que mudam | `tools/radio-falso`, contra uma imitação do Core Bluetooth |
| O app compila para iPhone e abre no simulador | CI |

| Hipótese | Como confirmar |
| --- | --- |
| A NOXOR Pro 3 usa o mesmo protocolo da H59 | teste guiado, etapas "Serviços" e "Bateria" |
| Sono e SpO₂ respondem sem abrir sessão | teste guiado, etapas "Sono" e "SpO₂" |
| HRV e estresse vêm em valor direto, e não multiplicados por 10 | comparar com o QWatch Pro |

## Armadilhas conhecidas

- **As telas não compilam em Linux.** Um erro de SwiftUI só aparece no CI do macOS; o job "IPA sem
  assinatura" é o mais rápido para descobrir.
- **Um envio novo cancela o CI em andamento** na mesma branch. Se só mudar documentos, o CI nem roda.
- **O horário da pulseira manda.** A chave de deduplicação usa o relógio local da medição, não o instante.
- **Nunca consuma `events` ou `incoming` duas vezes:** são fluxos de um único leitor. Uma conexão nova pede
  um canal novo.
- **`BandController` é o mesmo na demonstração.** Mudou o fluxo de conexão? Teste os dois.
- **O nome provisório "Vitality"** só pode aparecer em `Config/App.xcconfig` e nos documentos.

## Mapa rápido

| Quero mexer em | Vá para |
| --- | --- |
| Um comando ou formato | `BandProtocol/QCRequest.swift` (comandos e trava) e os coletores |
| Conexão e reconexão | `BandSync/BandController.swift`, `BandBluetooth/CoreBluetooth/` |
| O que uma tela calcula | `BandDashboard/DashboardBuilder.swift` |
| Uma tela | `App/Features/` |
| Cores e gráficos | `App/DesignSystem/` |
| Banco | `BandPersistence/Migrations.swift` (só acrescentar) |
