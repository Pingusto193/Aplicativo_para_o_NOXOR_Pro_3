# Passagem de contexto

Para quem continua o trabalho, pessoa ou agente. Leia depois do [AGENTS.md](AGENTS.md).

## Onde paramos

Software completo até onde dá para ir sem a pulseira. O app compila para iPhone, os testes passam e as telas
foram revisadas no simulador com dados demonstrativos. **Falta a única prova que importa: conversar com uma
NOXOR Pro 3 de verdade.** A pulseira ainda não chegou.

A pessoa instalou o app no iPhone pelo Sideloadly (commit `ee5d41f`) e ele abre. Depois pediu muitas animações: elas
estão no app e na prévia, e o IPA novo (commit `999b10d`) foi entregue em 01/01/2027. Falta ela instalar e dizer se o
movimento é suave. Próximos passos em [NEXT_STEPS.md](NEXT_STEPS.md).

## Mostrar o andamento à pessoa

Ela usa Windows e quer **ver** cada mudança sem reinstalar o app. Há três jeitos, do mais rápido ao mais fiel:

| Jeito | O que é |
| --- | --- |
| Página privada no Claude | a prévia viva, com vídeo e fotos do app nativo; não precisa instalar nada |
| `http://localhost:8000` | a mesma prévia no PC dela, com recarregamento automático ([guia](tools/previa/LEIA-ME.md)) |
| IPA | o app de verdade; precisa do Sideloadly e do cabo |

Uma mudança visual só está pronta nos três lugares:

1. Mude o app em `App/` e repita em `tools/previa/web`.
2. Rode `node tools/previa/conferir.mjs`, envie e espere o CI.
3. Tire do log as fotos e o vídeo (`docs/TESTING.md`) e olhe todos.
4. Atualize a página do Claude, chamada "Prévia do app". Ela é uma cópia de `tools/previa/web` mais o que só existe lá:
   `js/galeria.js`, `css/galeria.css`, um trecho do `index.html`, `img/` e `video/`. Leia esses arquivos na própria
   página antes de trocar. O endereço dela é privado e não entra neste repositório.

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
- **Um envio novo cancela o CI em andamento** na mesma branch. Se só mudar documentos ou a prévia, o CI nem roda.
- **`.task { }` do SwiftUI guarda os valores de quando começou.** O que depende de um valor que muda vai em
  `.onChange`; por isso a abertura já ficou presa uma vez.
- **O simulador do GitHub é lento.** Um vídeo aos saltos ou um teste que passa do prazo nem sempre é defeito do app.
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
| Uma animação | `App/DesignSystem/Motion/` e `tools/previa/web/js/motion.js` |
| Banco | `BandPersistence/Migrations.swift` (só acrescentar) |
