# Privacidade e segurança

## Princípios

1. As medições ficam no iPhone. O app **não tem código de rede**: sem conta, servidor, telemetria ou
   anúncio.
2. Nada sai do aparelho sem um toque em compartilhar.
3. O repositório é **público**. Nunca coloque nele medições, relatórios completos, credenciais ou o
   identificador da sua conta Apple.

## Onde fica cada coisa

| Dado | Lugar | Proteção |
| --- | --- | --- |
| Medições | SQLite no app | cifrado pelo iOS; acessível após o primeiro desbloqueio, para sincronizar em segundo plano |
| Preferências, nome e metas | `UserDefaults` | proteção padrão do iOS |
| Registro técnico | só na memória | some quando o app fecha |
| Exportação | arquivo temporário | só abre com o iPhone desbloqueado; apagado ao sair da tela |
| Relatório do teste | criado no envio | o resumo mostra só a estrutura dos pacotes (comando, número, data e tamanho); o completo avisa que contém medições |

Não há segredo para guardar, por isso o app não usa Keychain. Se um dia houver credencial, ela vai para lá.

## Backup

Desligado por padrão: o backup sai do aparelho e pode ir para o iCloud. A pessoa liga em **Perfil ›
Privacidade**, sabendo que sem ele os dados se perdem ao apagar o app.

## Exclusão

**Perfil › Privacidade › Apagar meus dados** pede confirmação e remove medições, noites, totais, bateria e
histórico de sincronizações. Não apaga nada da pulseira nem do QWatch Pro.

## O que vai para a pulseira

| Envio | Quando |
| --- | --- |
| Consultas de leitura | ao sincronizar |
| Medir a FC agora, fazer vibrar | ao tocar no botão |
| Hora do iPhone | só com autorização |
| Apelido neutro `app` | só com autorização, se sono e SpO₂ exigirem sessão |

Nome, peso, altura e conta nunca são enviados.

## Permissões do iOS

Só Bluetooth, pedida ao tocar em **Buscar pulseira**. Localização, contatos, fotos e Saúde não são usados.

## Limites médicos

As medições são estimativas de uma pulseira de uso geral. O app não diagnostica, não alerta sobre doenças e
não substitui um profissional de saúde.
