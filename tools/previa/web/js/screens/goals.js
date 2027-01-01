import { el } from '../dom.js';
import { icon } from '../icons.js';
import { rolling } from '../rolling.js';
import { sheet } from '../stage.js';
import { store } from '../store.js';
import { duration, grouped } from '../text.js';

/** Metas de passos e de sono. São escolha da pessoa: o app não recomenda valores. */
export function goalSheet(changed) {
  const { settings } = store;
  const before = `${settings.steps} ${settings.sleepMinutes}`;
  sheet({
    title: 'Metas', size: 'medium', closing: 'Pronto',
    onclose: () => `${settings.steps} ${settings.sleepMinutes}` !== before && changed(),
  }, () => [
    el('div', { class: 'list' },
      stepper('Passos por dia', 'steps', { low: 1000, high: 40_000, step: 500, format: grouped }),
      stepper('Sono por noite', 'sleepMinutes', { low: 240, high: 720, step: 15, format: duration })),
    el('p', { class: 'list-footer' }, 'Escolha o que faz sentido para você. As metas ficam só neste iPhone.'),
  ]);
}

function stepper(label, key, { low, high, step, format }) {
  const number = rolling(format(store.settings[key]), 'is-strong is-goal');
  const change = (amount) => {
    store.settings[key] = Math.min(high, Math.max(low, store.settings[key] + amount));
    number.setText(format(store.settings[key]));
    less.disabled = store.settings[key] === low;
    more.disabled = store.settings[key] === high;
  };
  const less = el('button', { type: 'button', 'aria-label': `Diminuir ${label}`, onclick: () => change(-step) }, icon('minus'));
  const more = el('button', { type: 'button', 'aria-label': `Aumentar ${label}`, onclick: () => change(step) }, icon('plus'));
  return el(
    'div', { class: 'row is-tall' }, el('div', { class: 'stack-tiny' }, el('span', { class: 'body-note' }, label), number),
    el('div', { class: 'stepper' }, less, more));
}
