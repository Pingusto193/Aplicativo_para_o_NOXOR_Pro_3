import { el } from '../dom.js';
import { spinner } from '../effects.js';
import { icon } from '../icons.js';
import { reveal } from '../reveal.js';
import { screen } from '../stage.js';
import { store } from '../store.js';

const symbols = {
  'sun.max': 'sun', 'moon.zzz': 'moon-line', 'arrow.up.heart': 'heart-up', 'figure.seated.side': 'chair', calendar: 'calendar',
  tray: 'tray', 'wifi.slash': 'no-signal',
};

/** Escolha do cenário fictício, com os mesmos nomes do app. */
export const demoScreen = ({ changeScenario, leave }) => (options) => {
  const marks = new Map();
  const show = () => {
    for (const [id, mark] of marks) {
      const isOpen = id === store.scenario.id;
      mark.replaceChildren(...(isOpen ? [el('span', { class: 'pops', role: 'img', 'aria-label': 'Em uso' }, icon('check'))] : []));
    }
  };
  const rows = store.catalog.scenarios.map((scenario) => {
    const mark = el('span', { class: 'row-mark' });
    marks.set(scenario.id, mark);
    return reveal(el(
      'button', {
        type: 'button', class: 'row is-scenario', id: `cenario-${scenario.id}`,
        async onclick() {
          mark.replaceChildren(spinner(20));
          await changeScenario(scenario.id);
          show();
        },
      },
      el('span', { class: 'bounces' }, icon(symbols[scenario.symbol])),
      el('span', { class: 'stack-tiny' }, el('span', {}, scenario.title), el('span', { class: 'note' }, scenario.summary)), mark), 'slide');
  });
  show();
  return screen(
    { title: 'Modo demonstração', isLarge: false, ...options },
    el('section', { class: 'group' }, el('h2', { class: 'list-header' }, 'Cenários'), el('div', { class: 'list' }, rows),
      el('p', { class: 'list-footer' }, 'Os dados são inventados e ficam em um banco separado, só na memória. Uma faixa no alto da tela avisa enquanto a demonstração estiver ligada. A sua pulseira continua sincronizando com os dados reais.')),
    el('div', { class: 'list' }, reveal(el(
      'button', { type: 'button', class: 'row is-link', onclick: leave }, 'Sair da demonstração'), 'slide')));
};
