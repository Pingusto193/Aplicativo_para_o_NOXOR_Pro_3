import { dayMark } from '../charts/daymark.js';
import { el } from '../dom.js';
import { icon } from '../icons.js';
import { animate, curveOf } from '../motion.js';
import { button } from '../pieces.js';
import { draws, queued, reveal, watch } from '../reveal.js';
import { store } from '../store.js';

/** Primeira abertura: o que o app faz e os dois caminhos, a pulseira ou a demonstração. */
export function welcomeScreen({ begin, explore }) {
  const isSmall = document.getElementById('telefone').clientHeight < 740;
  const mark = dayMark(isSmall ? 150 : 260);
  draws(mark, {
    play: () => setTimeout(() => animate(curveOf([0, 0, 0.58, 1], 1.6), mark.draw), 150), reset: () => mark.draw(0),
  });
  const point = (symbol, text, index) => queued(el(
    'li', {}, el('span', { class: 'bounces' }, icon(symbol)), el('span', {}, text)), index);
  const exploring = button('Explorar com dados demonstrativos', () => {
    exploring.setBusy(true, 'Preparando…');
    explore();
  }, { kind: 'secondary', id: 'explorar' });
  const scroll = el(
    'div', { class: 'scroll' }, reveal(el(
      'div', { class: 'welcome' }, mark,
      queued(el(
        'div', {}, el('h1', {}, 'Seu dia inteiro,', el('br'), 'em 24 horas'),
        el('p', {}, `O ${store.catalog.name} lê a sua pulseira direto por Bluetooth e guarda sono, batimentos e passos só neste iPhone.`)), 2),
      el('ul', {},
        point('lock-fill', 'Sem conta, sem servidor e sem internet', 4),
        point('radio-fill', 'Nada é apagado nem atualizado na pulseira', 5),
        point('stethoscope', 'Um teste guiado mostra o que a sua pulseira realmente responde', 6)),
      queued(el(
        'div', { class: 'welcome-actions' }, button('Começar com a minha pulseira', begin, { id: 'comecar' }), exploring), 8))));
  const node = el('section', { class: 'screen no-bar is-welcome', 'aria-label': 'Boas-vindas' }, scroll);
  node.scroll = scroll;
  watch(scroll);
  return node;
}
