# Compatibilidade da pulseira

## Situação atual

| Pulseira | Situação | Base |
| --- | --- | --- |
| **NOXOR Pro 3** | **Não testada** | Nenhuma fonte pública consultada cita este modelo |
| H59 | Decodificação testada com capturas reais; não testada com o app | `RealCaptures.swift` |
| HK50 | Idem, para dois comandos | `RealCaptures.swift` |

O indício a favor é um só: a NOXOR Pro 3 usa o **QWatch Pro**, o mesmo aplicativo da H59 e da HK50, que
compartilham este protocolo. Isso torna a compatibilidade provável, não certa: hardware, firmware e
recursos podem ser diferentes.

A página do produto (noxorpro.com.br) não pôde ser consultada no ambiente de desenvolvimento, que
bloqueia esse endereço. Nenhuma especificação foi presumida a partir dela.

## Como o app decide

O nome Bluetooth serve só para ordenar a lista da busca. O veredito vem de cinco verificações:

| Verificação | Como é feita |
| --- | --- |
| Canal de comandos | serviço e características presentes, com permissão de escrever e notificar |
| Canal detalhado | idem, para sono e SpO₂ |
| Bateria | resposta com verificação correta e nível entre 0 e 100 |
| Histórico | FC, atividade, estresse ou HRV em formato conhecido |
| Sono ou SpO₂ | resposta íntegra (CRC) em formato conhecido |

| Veredito | Condição |
| --- | --- |
| Compatível | as cinco passaram |
| Parcialmente compatível | comandos e histórico funcionam; sono e SpO₂ não |
| Incompatível | falta o canal de comandos ou a bateria não respondeu |
| Inconclusivo | ainda falta evidência |

Um aparelho incompatível não é guardado como "sua pulseira", e nenhum comando é enviado a quem não tem
o canal esperado.

## Como testar a sua pulseira

Leva uns 5 minutos. Você precisa do app instalado ([INSTALLATION_IOS.md](INSTALLATION_IOS.md)) e da
pulseira carregada.

1. No QWatch Pro, sincronize e anote bateria, passos de hoje, última FC e horário do sono de hoje.
2. Feche o QWatch Pro: no seletor de apps, arraste-o para cima.
3. Abra o app › **Perfil** › **Diagnóstico Bluetooth** › **Abrir teste guiado** › **Buscar e conectar**.
4. Toque em **Buscar pulseira** e autorize o Bluetooth quando o iPhone perguntar.
5. Toque na pulseira na lista. Se ela não estiver no alto, procure em "Outros aparelhos por perto". Se o
   iPhone perguntar se quer emparelhar, aceite.
6. Espere a primeira sincronização e feche essa tela. Com a pulseira no pulso, toque em **Começar teste** e
   deixe a tela ligada até o fim (cerca de 1 minuto).
7. Compare os valores mostrados com os que você anotou.
8. Toque em **Resumo técnico, sem medições** e envie o arquivo para quem estiver desenvolvendo.

O resumo não traz medições nem o identificador da pulseira. O relatório **completo** traz as suas
medições: não o publique no GitHub, que é aberto.

### O que cada resultado significa

| Etapa | Se falhar |
| --- | --- |
| Serviços Bluetooth | a pulseira usa outro protocolo; o resumo lista os serviços para estudo |
| Bateria | serviços iguais, mas conversa diferente; o registro mostra a resposta |
| FC, passos, estresse, HRV | confira se a medição automática está ligada no QWatch Pro |
| HRV ou estresse 10 vezes maior que no QWatch Pro | é uma escala diferente, fácil de ajustar: anote os dois valores |
| Sono e SpO₂ | repita com "Abrir sessão" ligado |
| FC ao vivo | ajuste a pulseira e fique com o braço parado |

## Teste rápido sem o app (opcional)

Dá para adiantar a verificação hoje, sem instalar nada nosso, com um leitor Bluetooth genérico e
gratuito da App Store, como o **LightBlue** ou o **nRF Connect**. Os nomes dos botões mudam entre
versões; a ideia é esta:

1. Feche o QWatch Pro, procure a pulseira no app e conecte.
2. Procure o serviço que começa com `6E40FFF0`. Se ele **não existir**, a pulseira usa outro protocolo:
   tire um print da lista de serviços e pare aqui.
3. Na característica que começa com `6E400003`, ligue as notificações ("Listen" ou "Subscribe").
4. Na que começa com `6E400002`, escolha escrever em **hexadecimal** e envie exatamente:

   ```text
   03000000000000000000000000000003
   ```

5. Em `6E400003` deve aparecer algo como `0340…`. O segundo par é a bateria em hexadecimal: `40` é 64%.
   Compare com o QWatch Pro.

Esse comando apenas pergunta a bateria. Não envie outros valores: alguns apagam ou reiniciam a pulseira.

## Registro de testes físicos

Preencha uma linha por teste. Enquanto a tabela estiver vazia, nada está validado.

| Data | iPhone / iOS | Pulseira / firmware | App | Veredito | Observações |
| --- | --- | --- | --- | --- | --- |
| – | – | – | – | – | Nenhum teste físico feito |

## Suportar outra pulseira

Implemente `BandDriver` (`BandBluetooth/Session/BandDriver.swift`) para o novo protocolo. Sincronização,
banco, análises e telas não mudam. Detalhes em [ARCHITECTURE.md](ARCHITECTURE.md#outra-pulseira).
