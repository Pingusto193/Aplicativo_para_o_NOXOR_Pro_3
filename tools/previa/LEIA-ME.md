# Prévia do app no navegador

As telas do app no navegador do Windows, em tamanho de iPhone, com as mesmas animações, botões, gráficos e
dados inventados. Serve para ver e testar sem gerar nem instalar o app.

**O que ela não faz:** não fala com a pulseira e não substitui o iPhone. É uma segunda versão das telas, feita
para mudar o visual rápido. O app de verdade continua sendo o de `App/`.

## Uma vez só: instalar o Python

1. Abra https://www.python.org/downloads/ e baixe a versão mais nova.
2. Na primeira tela do instalador, marque **Add python.exe to PATH** e clique em **Install Now**.

## Toda vez: abrir a prévia

1. Baixe o projeto por este endereço e extraia o ZIP em uma pasta fácil, como `Documentos`:
   https://github.com/Pingusto193/Aplicativo_para_o_NOXOR_Pro_3/archive/refs/heads/claude/eloquent-knuth-vh33un.zip
2. Abra a pasta extraída.
3. Clique na barra de endereço do Explorador de Arquivos, digite `cmd` e aperte Enter.
4. Na janela preta, digite e aperte Enter:

```bash
python tools/previa/servidor.py
```

5. No Chrome ou no Edge, abra **http://localhost:8000**.

Para parar, feche a janela preta.

## Os controles ao lado do iPhone

| Controle | Para que serve |
| --- | --- |
| Cenário | troca os dados inventados: dia normal, sono ruim, sem dados, pulseira desconectada… |
| Tema | escuro ou claro |
| Aparelho | iPhone 17 Pro ou iPhone SE, o menor aceito |
| Animações | Automáticas segue o computador; Sempre e Reduzidas forçam um dos dois |
| Carregamento | Demorado segura os moldes por 4 segundos, para dar tempo de ver |
| Repetir a abertura | mostra de novo a entrada do app |

Se as animações não aparecerem, o Windows está com elas desligadas. A prévia avisa e oferece **Ligar só aqui**.

## Ver as mudanças na hora

Com o servidor aberto, salvar um arquivo de `tools/previa/web` recarrega a página sozinha, na mesma tela em que
você estava. Mudanças feitas na nuvem chegam ao computador quando você baixa o projeto de novo ou faz
`git pull`.

## Para quem for mexer no código

| Onde | O que tem |
| --- | --- |
| `web/css/tokens.css` | cores, medidas e letras de `App/DesignSystem` |
| `web/css/motion.css`, `web/js/motion.js` | os ritmos de `App/DesignSystem/Motion` |
| `web/js/screens` | uma tela por arquivo |
| `web/js/charts` | os gráficos |
| `web/dados` | os números de cada cenário, calculados pelo código real do app |
| `Sources`, `gerar_dados.sh` | o programa que calcula esses números; precisa de Swift |

- **Uma mudança visual só está pronta quando entrou também no app.** A prévia imita o app, e não o contrário.
- Endereços diretos para testar uma tela: `?opening=no&tab=sono&scenario=poorSleep&theme=light&device=small`.
- Depois de mexer, rode a conferência. Ela abre tudo em um navegador e procura erros, gráficos sem cor, toques
  que não respondem e movimento que não para:

```bash
node tools/previa/conferir.mjs
```

- As letras são a Inter e a Mona Sans (licença OFL) e os ícones são do Phosphor (licença MIT). As licenças estão
  em `web/fontes`. A letra e os símbolos da Apple não podem ser distribuídos.
