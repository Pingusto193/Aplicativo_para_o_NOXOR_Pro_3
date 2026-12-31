# Arquitetura

## Visão geral

```text
App (SwiftUI)                        telas, navegação, sistema de design
  │  usa só DashboardBuilder, HealthDataProvider e BandController
  ▼
Packages/BandKit
  BandDashboard   monta o que cada tela mostra
  BandAnalytics   estatística, regularidade, recuperação, destaques
  BandSync        controlador da pulseira, sincronização, fontes de dados
  BandDemo        cenários fictícios e pulseira simulada
  BandPersistence SQLite, migrações, exportação
  BandBluetooth   Core Bluetooth, sessão, estados, diagnóstico
  BandProtocol    quadros, comandos, decodificadores
  BandCore        modelos, dia civil, procedência, catálogo
```

As dependências só descem. `BandProtocol` não sabe o que é Bluetooth, `BandBluetooth` não sabe o que é
banco, e nenhuma tela importa `CoreBluetooth`. O pacote não tem dependências externas e seus testes rodam
em Linux, sem Mac.

## Do rádio à tela

1. `CoreBluetoothCentral` implementa `BluetoothCentral` e entrega eventos por `AsyncStream`.
2. `BandSession` (ator) valida estrutura e permissões, envia um pedido por vez, remonta quadros,
   aplica limites de tempo e registra tudo em `BandLog`.
3. `QCBandDriver` traduz o protocolo para o domínio (`BandBatch`).
4. `SyncEngine` planeja o que falta, grava em `HealthStore` e anota o resultado em `SyncRun`.
5. `BandController` (`@MainActor`, observável) coordena busca, conexão, consentimentos e reconexão.
6. `DashboardBuilder` lê o banco e devolve um retrato pronto para a tela.

## Máquina de estados

`BandStateMachine` é uma função pura, testada sem rádio.

```text
Bluetooth indisponível / Permissão negada
        │ rádio pronto
Desconectado ──► Buscando ──► Conectando ──► Conectado ──► Identificando
     ▲                                                        │
     │                              Dispositivo incompatível ◄┤
     │                                                        ▼
     └──── queda da ligação ◄──── Sincronizando ──► Sincronização concluída
                                        └──► Erro de comunicação
```

Uma pulseira já conhecida que deixa de responder vira **erro de comunicação**, nunca "incompatível".

## Reconexão e segundo plano

- Ao perder a ligação, o app deixa um pedido de conexão aberto no iOS, sem ficar tentando. O sistema
  conclui quando a pulseira volta ao alcance.
- `bluetooth-central` e a restauração de estado permitem que o iOS acorde o app quando a pulseira envia
  algo ou volta ao alcance. Isso **não garante** execução contínua: o iOS decide, e fechar o app pelo
  seletor interrompe tudo até a próxima abertura.
- Durante a leitura, o app pede ao iOS alguns segundos a mais (`BackgroundTime`), para bloquear a tela não
  cortar uma sincronização no meio.
- O app não depende disso: a pulseira guarda cerca de 7 dias, e cada conexão traz o que falta.
- Desconectar manualmente desliga a reconexão automática.
- Se a pulseira avisar que a lista de serviços mudou, `CoreBluetoothLink` refaz a descoberta e as assinaturas
  na mesma conexão e repete o que estava pendente.

## Fontes de dados

`HealthDataProvider` é o contrato das telas.

| Fonte | Banco | Pulseira |
| --- | --- | --- |
| `BluetoothDataProvider` | arquivo, tipo `real` | Core Bluetooth |
| `MockDataProvider` | memória, tipo `demo` | `SimulatedBand` pela mesma pilha |
| `HealthKitDataProvider` | futuro | – |

A demonstração usa o mesmo `BandController`: conectar, sincronizar e diagnosticar nela exercita o código
real. A procedência é decidida pelo tipo do banco, então uma pulseira simulada não consegue gravar dados
como reais.

## Concorrência

Swift 6 com verificação completa. O app usa `MainActor` por padrão; banco e sessão são atores. O que o
SwiftUI pode chamar fora da thread principal é marcado `nonisolated`. Não há `DispatchQueue` fora da
camada Core Bluetooth.

## Extensões previstas

### Outra pulseira

Implemente `BandDriver` e, se o GATT for diferente, uma sessão própria. O registro de drivers por
estrutura GATT entra quando existir o segundo.

### App Saúde

Uma `HealthKitDataProvider`, opcional e com autorização própria. Leitura e gravação separadas.

### Treinos e musculação

Não implementados, por decisão de escopo. O caminho reservado é um módulo `BandWorkouts` com exercício,
série, repetições, carga e descanso, e tabelas novas por migração. A aba Atividade já separa evolução de
resumo do dia, e o destaque de sono e desempenho entra como mais uma `InsightRule`.

### Recuperação

`RecoveryModel` tem versão e explicação próprias. Um modelo novo é outra implementação; o app mostra
sempre qual versão está em uso.

### Inteligência artificial

`InsightRule` recebe séries locais e devolve texto com o método usado. Uma integração externa seria outra
regra, opcional, desligada por padrão e com consentimento explícito antes de qualquer envio. A versão 1
não acessa a internet.

## Projeto Xcode

`BandApp.xcodeproj` usa pastas sincronizadas: um arquivo novo em `App/`, `AppTests/` ou `AppUITests/` entra
no alvo sozinho. Nome e identificador do app ficam só em `Config/App.xcconfig`.
