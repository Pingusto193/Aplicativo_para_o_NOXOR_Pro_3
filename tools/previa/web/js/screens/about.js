import { dayMark } from '../charts/daymark.js';
import { el } from '../dom.js';
import { animate, motion } from '../motion.js';
import { card, divided } from '../pieces.js';
import { draws, queued } from '../reveal.js';
import { screen } from '../stage.js';
import { store } from '../store.js';

const credits = [
  ['OpenHK50', 'Capturas reais usadas nos testes. Licença MIT.', 'github.com/Adventnl/OpenHK50'],
  ['h59-band-application', 'Capturas reais usadas nos testes. Licença MIT.', 'github.com/krishnakrsingh/h59-band-application'],
  ['qring', 'Documentação do protocolo. Licença MIT.', 'github.com/qlam-ai/qring'],
  ['colmi_r02_client', 'Documentação do protocolo. Licença MIT.', 'github.com/tahnok/colmi_r02_client'],
  ['OpenH59, bandinha, colmi-docs e Gadgetbridge', 'Fatos sobre o protocolo, sem reuso de código.', 'Endereços no repositório'],
];

/** Sobre o app, com os textos da tela de verdade. */
export function aboutScreen(options) {
  const mark = dayMark(150);
  draws(mark, { play: () => animate(motion.sweep, mark.draw), reset: () => mark.draw(0) });
  const paragraph = (title, text) => card(el('h3', { class: 'section' }, title), el('p', { class: 'body-note' }, text));
  const { name, version } = store.catalog;
  return screen(
    { title: 'Sobre', isLarge: false, ...options },
    card(
      el('div', { class: 'centered' }, mark), queued(el('h2', { class: 'greeting' }, name), 1),
      queued(el('p', { class: 'body-note' }, `Versão ${version}`), 2),
      queued(el('p', { class: 'small-body' }, 'Aplicativo pessoal para ler a sua pulseira diretamente, sem conta e sem servidor.'), 3)),
    paragraph('Não é um dispositivo médico', 'Os valores são estimativas de uma pulseira de uso geral. Não servem para diagnosticar, tratar ou acompanhar doenças. Se algo preocupar você, procure um profissional de saúde.'),
    paragraph('Projeto independente', 'Sem vínculo com a NOXOR, com o QWatch Pro ou com o fabricante da pulseira. As marcas pertencem aos seus donos e aparecem só para identificar a compatibilidade.'),
    card(
      el('h3', { class: 'section' }, 'Créditos'),
      el('p', { class: 'body-note' }, 'O protocolo foi entendido graças a estes projetos abertos. O código do app é próprio.'),
      credits.map(([project, detail, address]) => [divided(), el(
        'div', { class: 'stack-tiny' }, el('b', { class: 'small-body' }, project), el('span', { class: 'note' }, detail), el('code', {}, address))])));
}
