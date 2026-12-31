# Instalar no iPhone

Você usa Windows. O caminho recomendado não precisa de Mac nem de pagamento: o GitHub compila o app e
um programa no seu PC o assina com a sua conta Apple e o instala.

O iPhone precisa ter **iOS 17 ou mais novo** (do XS e do XR, de 2018, em diante). Confira em **Ajustes ›
Geral › Sobre**.

| Caminho | Precisa de Mac | Custo | Validade | Quando usar |
| --- | --- | --- | --- | --- |
| **A. GitHub + Sideloadly** | não | grátis | 7 dias, renovável | agora |
| B. Mac com Xcode | sim | grátis | 7 dias, renovável | se tiver acesso a um Mac |
| C. Mac remoto alugado | não | pago | igual ao B | só com sua decisão de gastar |
| D. Apple Developer Program | não, com o GitHub | US$ 99 por ano | 1 ano (TestFlight: 90 dias por versão) | quando quiser parar de renovar |

A validade de 7 dias é uma regra da Apple para contas gratuitas. **Renovar não apaga os seus dados**,
desde que você reinstale por cima, sem remover o app.

## A. Windows, sem Mac

### 1. Baixe o app compilado

Se o arquivo `BandApp-sem-assinatura.ipa` já foi entregue a você em uma conversa, pule para o passo 2.

1. Entre em
   <https://github.com/Pingusto193/Aplicativo_para_o_NOXOR_Pro_3/actions> com a sua conta do GitHub.
2. Abra a execução mais recente com um ✓ verde.
3. No fim da página, em **Artifacts**, baixe **ipa-sem-assinatura**.
4. Extraia o `.zip`. Dentro está `BandApp-sem-assinatura.ipa`.

**Guarde esse arquivo no PC:** é ele que você usa a cada renovação. No GitHub ele some depois de 90 dias;
qualquer mudança no código gera outro. O botão **Actions › CI › Run workflow** faz o mesmo sem mudar nada,
mas só aparece quando o projeto estiver na branch `main`.

### 2. Prepare o PC

1. Se você tem o iTunes ou o iCloud da Microsoft Store, desinstale-os: o Sideloadly precisa das versões
   do site da Apple.
2. Instale o **iTunes** e o **iCloud** pelos links que estão em <https://sideloadly.io> e reinicie o PC.
3. Instale o **Sideloadly**, na mesma página.

### 3. Instale

1. Conecte o iPhone ao PC com o cabo e toque em **Confiar** no aparelho.
2. No Sideloadly, arraste o arquivo `.ipa` para a janela.
3. Informe a sua conta Apple em **Apple ID** e clique em **Start**.
4. Digite a senha e o código de verificação **no Sideloadly**, nunca em conversas ou no GitHub.

O Sideloadly envia a conta para a Apple para emitir o certificado. Se preferir não usar a sua conta
principal, crie outra só para isso em <https://account.apple.com>.

### 4. Autorize no iPhone

1. **Ajustes › Geral › VPN e Gerenciamento de Dispositivo** › toque na sua conta › **Confiar**.
2. **Ajustes › Privacidade e Segurança › Modo de Desenvolvedor** › ligue e reinicie o iPhone. A opção só
   aparece depois da primeira instalação.
3. Abra o app.

### 5. Renove antes de vencer

Repita o passo 3 a cada 7 dias, por cima da versão instalada. O Sideloadly tem uma renovação automática,
mas o próprio site avisa que ela nem sempre funciona: não conte só com ela.

Por segurança, exporte os seus dados de vez em quando: **Perfil › Exportar**.

## B. Com um Mac

1. Instale o Xcode 26 pela App Store e abra `BandApp.xcodeproj`.
2. Em **Xcode › Settings › Accounts**, entre com a sua conta Apple.
3. Crie o arquivo `Config/Local.xcconfig`, que o Git ignora, com o código do seu time (está em
   **Signing & Capabilities**):

   ```text
   DEVELOPMENT_TEAM = ABCDE12345
   ```

4. Conecte o iPhone, escolha-o no alto da janela e pressione **⌘R**.
5. Se o Xcode reclamar do identificador, troque `APP_BUNDLE_IDENTIFIER` no mesmo arquivo por um só seu.

## C. Mac remoto

Serviços como MacinCloud e MacStadium alugam um Mac pela internet. O passo a passo é o do caminho B, mas
o iPhone não chega até lá por cabo: use o Mac remoto só para gerar o `.ipa` e instale pelo caminho A.
Não há vantagem sobre o GitHub, que é gratuito para este repositório.

## D. Apple Developer Program

Por US$ 99 ao ano, a assinatura dura 1 ano e o TestFlight instala atualizações pela internet. O passo que
falta no projeto é configurar a assinatura no GitHub Actions com segredos do repositório. Isso só deve
ser feito depois que você decidir assinar o programa.

## O que o simulador prova

O GitHub também abre o app em um iPhone simulado, roda os testes e tira fotos das telas. Isso valida
telas, banco e cálculos. **Não valida o Bluetooth**: o simulador não tem rádio. Só um iPhone físico com a
pulseira por perto prova a comunicação.

## Problemas comuns

| Sintoma | O que fazer |
| --- | --- |
| "Não foi possível verificar o app" | refaça o item 1 do passo 4, com internet ligada |
| O app abre e fecha na hora | a validade venceu: reinstale por cima |
| "Maximum number of apps" | a conta gratuita permite 3 apps por aparelho; remova outro instalado assim |
| O Sideloadly não funciona de jeito nenhum | o [AltStore](https://faq.altstore.io) faz o mesmo papel, com o mesmo arquivo |
| O Sideloadly não vê o iPhone | reinstale o iTunes pelo site da Apple e troque de cabo |
| O app não pede o Bluetooth | ele só pede quando você toca em **Buscar pulseira** |
| A pulseira não aparece na busca | feche o QWatch Pro; ligue e desligue o Bluetooth do iPhone |

## Fontes

[Comparação de contas da Apple](https://developer.apple.com/support/compare-memberships/) ·
[Perguntas frequentes do Sideloadly](https://sideloadly.io/faq) ·
[Executores do GitHub](https://github.com/actions/runner-images)
