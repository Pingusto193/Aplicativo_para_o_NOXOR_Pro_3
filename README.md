# Vitality (nome provisório)

Aplicativo nativo para iPhone que lê a pulseira **NOXOR Pro 3** diretamente por Bluetooth, para substituir
aos poucos o QWatch Pro. Uso pessoal, sem conta, sem servidor e sem mensalidade.

> **Situação: versão de desenvolvimento.** O app instala e abre no iPhone e funciona com dados demonstrativos.
> **A comunicação com uma NOXOR Pro 3 de verdade ainda não foi testada.** O próximo passo é o
> [teste guiado](docs/DEVICE_COMPATIBILITY.md#como-testar-a-sua-pulseira) com a pulseira.

| Hoje | Sono | Coração | Atividade |
| --- | --- | --- | --- |
| ![Mostrador de 24 horas com sono, passos e batimentos](docs/imagens/hoje.jpg) | ![Hipnograma da noite](docs/imagens/sono.jpg) | ![Frequência cardíaca em 30 dias](docs/imagens/coracao.jpg) | ![Passos por dia na semana](docs/imagens/atividade.jpg) |

*Fotos do simulador, com dados demonstrativos.*

## O que já existe

- **Hoje**: o dia em um mostrador de 24 horas, recuperação sem nota inventada e destaques com método visível.
- **Sono**: hipnograma interativo, estágios, evolução de 7 dias a 1 ano e regularidade.
- **Saúde**: frequência cardíaca, HRV, SpO₂ e estresse, com médias, extremos, comparações e medição ao vivo.
- **Atividade**: passos, distância, calorias, hora a hora e metas configuráveis.
- **Perfil**: pulseira, diagnóstico Bluetooth, exportação CSV e JSON, privacidade e modo demonstração.
- **Bluetooth**: busca, identificação por estrutura e respostas, sincronização incremental, reconexão
  automática e um teste que gera relatório de compatibilidade.

## Começar

| Quero | Leia |
| --- | --- |
| Instalar no iPhone usando Windows | [docs/INSTALLATION_IOS.md](docs/INSTALLATION_IOS.md) |
| Ver as telas no navegador do Windows | [tools/previa/LEIA-ME.md](tools/previa/LEIA-ME.md) |
| Testar a minha pulseira | [docs/DEVICE_COMPATIBILITY.md](docs/DEVICE_COMPATIBILITY.md) |
| Saber o que falta | [PROJECT_STATUS.md](PROJECT_STATUS.md) e [NEXT_STEPS.md](NEXT_STEPS.md) |
| Continuar o desenvolvimento | [HANDOFF.md](HANDOFF.md) e [AGENTS.md](AGENTS.md) |

Para retomar com um agente de código, abra o repositório e digite **"Continue."**

## Documentos

[Arquitetura](docs/ARCHITECTURE.md) · [Protocolo Bluetooth](docs/BLE_PROTOCOL.md) ·
[Dados](docs/DATA_MODELS.md) · [Testes](docs/TESTING.md) · [Design](docs/DESIGN_SYSTEM.md) ·
[Privacidade](docs/PRIVACY.md) · [Decisões](docs/DECISIONS.md) · [Roteiro](ROADMAP.md) ·
[Mudanças](CHANGELOG.md) · [Avisos de terceiros](THIRD_PARTY_NOTICES.md)

## Mudar o nome do app

Altere `APP_DISPLAY_NAME` em [Config/App.xcconfig](Config/App.xcconfig). É o único lugar.

## Avisos

- **Não é um dispositivo médico.** Os valores são estimativas e não servem para diagnóstico.
- Projeto independente, sem vínculo com a NOXOR, o QWatch Pro ou o fabricante da pulseira.
- Este repositório é público: nunca envie medições, relatórios completos ou credenciais.
