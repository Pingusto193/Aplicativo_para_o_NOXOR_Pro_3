# Mudanças

Formato inspirado no [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## [0.1.0] · em desenvolvimento

### Adicionado

- Animações no app inteiro: abertura, entrada dos blocos, moldes de carregamento, gráficos que se desenham, números
  que giram, busca e conexão da pulseira, batimento ao vivo e comemoração da meta. Com Reduzir Movimento, tudo
  aparece no estado final.
- Prévia de desenvolvimento no navegador (`tools/previa`): cópia das telas em tamanho de iPhone, com as mesmas
  animações, números gerados pelo código real do BandKit, recarregamento automático e conferência em um comando.
- Parte do CI que grava um percurso curto do app em vídeo (`AppUITests/VideoTests.swift`).
- Aplicativo SwiftUI com Hoje, Sono, Saúde, Atividade e Perfil, em temas escuro e claro.
- Mostrador de 24 horas, hipnograma, evolução de 7 dias a 1 ano, regularidade e tabelas de valores.
- Conexão guiada, reconexão automática, sincronização incremental e frequência cardíaca ao vivo.
- Diagnóstico: teste guiado com relatório, serviços GATT e registro da comunicação.
- Decodificação de bateria, FC, HRV, estresse, SpO₂, sono, passos, distância e calorias.
- Lista fechada de comandos, com segunda barreira antes de cada escrita.
- Banco local com migrações, deduplicação por horário da pulseira, exportação CSV e JSON e exclusão.
- Modo demonstração com sete cenários e pulseira simulada, em banco separado.
- Recuperação por comparação com o próprio histórico, sem percentual.
- CI com testes em Linux, simulador com fotos das telas e IPA sem assinatura.
- Testes do código do rádio contra uma imitação do Core Bluetooth, inclusive com imprevistos sorteados.
- Verificação de memória e de corridas de dados em todos os testes do pacote, por comando e no CI.
- Identificador da pulseira na tela Pulseira, que pode ser copiado.
- Brilho discreto da cor de destaque no alto das telas, conforme o guia de design.

### Corrigido

- As fotos automáticas das telas não saem mais repetidas quando o dedo começa em cima de um gráfico.
- Perfil, Qualidade das medições e Modo demonstração ganharam o brilho do alto que as outras telas já tinham.

### Pendente

- Nenhuma função foi validada com uma NOXOR Pro 3 real.
