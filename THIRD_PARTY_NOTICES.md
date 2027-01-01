# Avisos de terceiros

O aplicativo **não inclui código de terceiros** e não tem dependências externas: usa apenas os
frameworks da Apple e a biblioteca SQLite que já vem no iOS (domínio público).

## Dados incluídos nos testes

O arquivo `Packages/BandKit/Tests/BandProtocolTests/RealCaptures.swift` contém quadros Bluetooth
gravados de pulseiras reais por outros projetos, usados somente para testar os decodificadores.
Eles não fazem parte do aplicativo instalado.

### h59-band-application

<https://github.com/krishnakrsingh/h59-band-application> — quadros de uma H59.

> MIT License
>
> Copyright (c) 2026 Krishna Kumar Singh

### OpenHK50

<https://github.com/Adventnl/OpenHK50> — quadros de uma HK50.

> MIT License
>
> Copyright (c) 2026 OpenHK50 contributors

### Texto da licença MIT (vale para os dois projetos acima)

> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
> associated documentation files (the "Software"), to deal in the Software without restriction,
> including without limitation the rights to use, copy, modify, merge, publish, distribute,
> sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or
> substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
> NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
> NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
> DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT
> OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Letras e ícones da prévia no navegador

Ficam só em `tools/previa/web` e não entram no aplicativo. O texto completo de cada licença está em
`tools/previa/web/fontes`.

| Material | Licença | Titular |
| --- | --- | --- |
| [Inter](https://github.com/rsms/inter) | SIL Open Font License 1.1 | The Inter Project Authors |
| [Mona Sans](https://github.com/github/mona-sans) | SIL Open Font License 1.1 | The Mona Sans Project Authors |
| [Phosphor](https://github.com/phosphor-icons/core) | MIT | Phosphor Icons |

## Fontes consultadas sem reaproveitamento de código

O formato dos pacotes foi estudado nestas fontes. Só foram usados **fatos** sobre o protocolo
(identificadores, posições de bytes, significados); toda a implementação foi escrita do zero.

| Projeto | Licença | Uso |
| --- | --- | --- |
| [OpenH59](https://github.com/LudovicoPiccolo/OpenH59) | sem licença declarada | fatos do protocolo |
| [colmi-docs](https://github.com/Puxtril/colmi-docs) | sem licença declarada | fatos do protocolo |
| [bandinha](https://github.com/guidojacoo/bandinha) | sem licença declarada | fatos do protocolo |
| [Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge) | AGPL-3.0 | fatos do protocolo |
| [qring](https://github.com/qlam-ai/qring) | MIT | fatos do protocolo |
| [colmi_r02_client](https://github.com/tahnok/colmi_r02_client) | MIT | fatos do protocolo |

QWatch Pro, NOXOR e os demais nomes citados pertencem aos seus titulares. Este projeto não tem
vínculo com nenhum deles.
