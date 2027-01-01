# Decisões

Registro curto do que foi decidido e por quê. Para mudar uma decisão, acrescente outra que a substitua.

## Produto

**D1. Nome configurável.** Nome e identificador só em `Config/App.xcconfig`. "Vitality" é provisório.

**D2. Escuro por padrão.** Pedido do projeto. Claro e automático ficam em Perfil.

**D3. Nenhum percentual de recuperação.** Não existe fórmula validada para esta pulseira. O app mostra HRV,
FC de repouso e sono ao lado da faixa habitual da própria pessoa, com 14 dias no mínimo.

**D4. A comparação descreve, não julga.** "Subiu" e "caiu", sem verde e vermelho: um valor maior nem sempre
é melhor.

**D5. Sem treinos na versão 1.** Só o caminho está documentado, para não atrasar a validação do Bluetooth.

## Plataforma

**D6. iOS 17 no mínimo.** Traz `@Observable`, seleção em Swift Charts e `sensoryFeedback`, e cobre do iPhone
XS em diante. iOS 26 excluiria aparelhos sem ganho para o objetivo.

**D7. Swift 6 com verificação completa de concorrência.** Bluetooth, banco e telas rodam em paralelo; o
compilador passa a apontar corridas de dados.

**D8. SQLite direto, em vez de SwiftData.** Precisamos de chave de deduplicação composta, migrações
explícitas, agregações por dia e testes em Linux. O SwiftData não oferece os quatro. O custo é uma camada
própria de 150 linhas.

**D9. Sem dependências externas.** Tudo o que o app precisa vem do iOS.

**D10. Pacote separado, testável em Linux.** O dono do projeto usa Windows, e a maior parte da lógica pode
ser verificada sem Mac.

**D11. Projeto Xcode escrito à mão, com pastas sincronizadas.** Dispensa XcodeGen, e arquivos novos entram
sozinhos.

## Bluetooth

**D12. O nome do aparelho nunca decide.** Só estrutura GATT e respostas válidas.

**D13. Lista fechada de comandos.** Cada um tem uma classe de segurança. Os destrutivos não têm construtor, e
uma segunda barreira confere os bytes antes de cada escrita.

**D14. Relógio só com autorização.** É a única configuração que o app muda. Sem ela o histórico pode sair
deslocado, então o app pergunta uma vez, depois da primeira sincronização.

**D15. Canal detalhado sem sessão, primeiro.** As fontes divergem sobre a necessidade de abrir sessão. O app
tenta sem e só oferece a alternativa se a pulseira não responder.

**D16. Formato de estresse e HRV descoberto na resposta.** Ver BLE_PROTOCOL.md.

**D17. Reconexão pelo sistema.** Um pedido de conexão pendente no iOS, sem tentativas repetidas, para poupar
bateria.

**D18. Pulseira conhecida que não responde é erro de comunicação.** Chamá-la de incompatível seria falso.

## Dados

**D19. Chave no relógio local da pulseira.** Ela não conhece fusos. Usar o instante absoluto duplicaria o
histórico em uma viagem.

**D20. Banco separado para a demonstração.** Em memória, com recusa dupla. A procedência vem do tipo do
banco.

**D21. A demonstração usa a pilha Bluetooth real com uma pulseira simulada.** Assim a conexão pode ser
experimentada sem pulseira, e o código testado é o mesmo.

**D22. Fora do backup por padrão.** Dados de saúde só saem do aparelho por escolha.

**D23. CSV no formato do Excel em português.** `;`, vírgula decimal e BOM. O JSON cobre o uso técnico.

**D24. Cálculos com regra visível.** Cada destaque mostra o método. Convenções do app, como a escala de
regularidade, dizem que são convenções.

## Movimento

**D31. Animação com motivo.** Entradas, gráficos que se desenham e números que giram acontecem uma vez, quando
o conteúdo chega. Repetição sem fim só existe enquanto o app carrega, busca, sincroniza ou mede. Uma tela que se
mexe parada cansa e gasta bateria.

**D32. Molde de carregamento por pelo menos 0,4 s.** O banco local responde tão rápido que o molde viraria uma
piscada. É o único lugar em que o app espera de propósito, e a espera não passa disso.

## Projeto

**D25. Só fatos de projetos sem licença ou AGPL.** OpenH59, bandinha, colmi-docs e Gadgetbridge foram lidos
para entender o protocolo; nenhum código foi copiado. Capturas usadas em testes vêm de projetos MIT, com
atribuição.

**D26. IPA sem assinatura no GitHub.** Assinar no CI exigiria guardar credenciais. A assinatura é feita no PC
do dono, com a conta dele.

**D27. Resumo técnico mostra a estrutura, não as medições.** A pulseira só existe na casa do dono, então o
relatório precisa servir para estudo a distância. Comando, número do pacote, data e tamanho aparecem; os
valores não. De um pacote que falha na verificação só saem os dois primeiros bytes.

**D28. Toque nos gráficos em UIKit.** Com os gestos do SwiftUI, deslizar o dedo a partir de um gráfico não
rolava a página, o que os testes no simulador mostraram. Um reconhecedor do UIKit só assume o toque depois
de o dedo ficar parado um instante.

**D29. Escrita sem confirmação.** As pulseiras da família aceitam os dois modos, mas todos os projetos que
comprovadamente conversam com elas usam o modo sem confirmação. O app segue o caminho provado; quem percebe
uma entrega que falhou é o prazo de resposta de cada pedido.

**D30. Código do rádio testado contra uma imitação do Core Bluetooth.** O simulador do iPhone não tem
Bluetooth, e sem isso esse código rodaria pela primeira vez no aparelho do dono. A imitação reproduz os
comportamentos que mais causam erro: avisos atrasados, conexão que demora a encerrar, serviços que mudam.
Ela não prova nada sobre a pulseira.

**D33. Prévia das telas no navegador, sem trocar a tecnologia do app.** O dono do projeto usa Windows, e o
SwiftUI só abre em um Mac. Refazer o app em uma tecnologia de páginas daria recarregamento automático, mas
custaria reescrever o Bluetooth em segundo plano e o banco, que já estão testados. A prévia repete o visual em
HTML e usa os números calculados pelo código real do app. O preço é repetir nela cada mudança de tela. Usa letras
e ícones livres, porque os da Apple não podem ser distribuídos.
