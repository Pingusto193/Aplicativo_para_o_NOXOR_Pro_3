import { el, present } from './dom.js';
import { icon } from './icons.js';
import { ripple, spinner } from './effects.js';
import { draws, queued, reveal } from './reveal.js';
import { rolling } from './rolling.js';

/** Peças que todas as telas usam, iguais às de Components.swift. */

/** Cartão: entra com um movimento curto e, a partir daí, o que está dentro se desenha. */
export const card = (...children) => reveal(el('div', { class: 'card' }, ...children));
/** O mesmo, com as partes mais juntas. */
export const closeCard = (...children) => reveal(el('div', { class: 'card is-close' }, ...children));
/** O mesmo, com as partes mais afastadas. */
export const wideCard = (...children) => reveal(el('div', { class: 'card is-wide' }, ...children));

/** Título de cartão: símbolo na cor do assunto, texto na cor do texto. */
export function cardHeader({ symbol, color, title }, opensMore = false) {
  return el(
    'div', { class: 'card-header' },
    el('span', { class: 'bounces', style: { color } }, icon(symbol)), el('span', { class: 'name' }, title),
    opensMore && icon('forward', { class: 'more' }));
}

export function sectionTitle(text) {
  return reveal(el('h2', { class: 'section-title' }, text));
}

/** Um número com a sua unidade, menor e mais discreta. */
export function figure(value, unit = '', size = '') {
  const number = rolling(value);
  const label = el('span', { class: 'unit' }, unit);
  const node = el('span', { class: `figure ${size}` }, number, label);
  node.update = (nextValue, nextUnit = '') => {
    number.setText(nextValue);
    label.textContent = nextUnit;
  };
  return node;
}

export function fact(label, value, unit = '') {
  const number = figure(value, unit, 'is-small');
  const node = el('div', { class: 'fact' }, el('span', { class: 'caption' }, label), number);
  node.update = number.update;
  return node;
}

export const facts = (...children) => el('div', { class: 'facts' }, ...children);

/** Leitura fixa acima dos gráficos: mostra o resumo ou o ponto sob o dedo, sem mexer no resto. */
export function readout(content) {
  const label = el('span', { class: 'caption' });
  const number = figure(content.value, content.unit);
  const detail = el('span', { class: 'detail' });
  const node = el('div', { class: 'readout' }, label, el('div', { class: 'line' }, number, detail));
  node.update = (next) => {
    label.textContent = next.label;
    number.update(next.value, next.unit);
    detail.textContent = next.detail ?? '';
  };
  node.update(content);
  return node;
}

/** Situação com símbolo e texto; a cor só reforça. */
export function statusLabel({ text, symbol, tone, isWorking = false }) {
  return el(
    'span', { class: 'status-label' },
    el('span', { class: isWorking ? 'works' : 'fades', style: { color: `var(--${tone})` } }, icon(symbol)),
    el('span', {}, text));
}

/** Marca de legenda no formato do que ela representa. */
export const legendKey = (shape, color) => el('i', { class: `key ${shape}`, style: { color } });

const arrows = { up: 'up-right', down: 'down-right', stable: 'right' };

/** Variação em relação ao período anterior: seta e texto, sem julgar se é bom ou ruim. */
export function comparisonText(comparison, describe, unavailable) {
  if (!comparison) return el('p', { class: 'note' }, unavailable);
  return el('p', { class: 'comparison' }, icon(arrows[comparison.direction]), describe(comparison));
}

export const divided = () => el('hr', { class: 'divided' });
export const caption = (text) => el('p', { class: 'note' }, text);

export function infoRow(label, value) {
  return el('div', { class: 'info-row' }, el('span', {}, label), el('span', { class: 'value' }, value));
}

/** Seletor de período. O destaque desliza até a opção escolhida. */
export function segments(name, options, selected, choose) {
  const node = el('div', { class: 'segments', role: 'group', 'aria-label': name, style: { '--count': options.length } });
  const mark = (id) => {
    node.style.setProperty('--index', options.findIndex((option) => option.id === id));
    node.querySelectorAll('button').forEach((button, index) => {
      button.setAttribute('aria-pressed', options[index].id === id);
    });
  };
  node.append(...options.map((option) => el(
    'button', {
      type: 'button',
      onclick() {
        if (this.getAttribute('aria-pressed') === 'true') return;
        mark(option.id);
        choose(option.id);
      },
    }, option.title)));
  mark(selected);
  return node;
}

/** Botão que pode ficar ocupado: mostra o cometa e troca de título. */
export function button(title, action, { kind = 'primary', id, symbol } = {}) {
  const text = el('span', {}, title);
  const node = el('button', { type: 'button', class: `action ${kind} press`, id, onclick: action }, symbol && icon(symbol), text);
  node.setBusy = (isBusy, nextTitle = title) => {
    node.disabled = isBusy;
    text.textContent = nextTitle;
    node.querySelector('.spinner')?.remove();
    if (isBusy) node.prepend(spinner(18, 'currentColor'));
  };
  return node;
}

/** Ação discreta dentro de um cartão, como "Ver valores". */
export function textButton(symbol, title, action) {
  return el('button', { type: 'button', class: 'text-action press', onclick: action }, icon(symbol), title);
}

/** Cartão que abre outra tela. */
export function cardButton(content, label, action) {
  return el('button', { type: 'button', class: 'card-button press', 'aria-label': label, onclick: action }, content);
}

/** Mensagem para quando ainda não há o que mostrar, com o próximo passo. */
export function emptyMessage({ symbol, title, detail }, ...actions) {
  const wave = ripple('var(--tertiary)');
  const mark = el('span', { class: 'empty-symbol' }, el('span', { class: 'bounces' }, icon(symbol)), wave);
  draws(mark, { play: wave.go, reset: wave.rest });
  return card(
    mark, queued(el('h2', { class: 'empty-title' }, title), 1), queued(el('p', { class: 'body-note' }, detail), 2),
    ...present(actions));
}

/** Chave liga e desliga. */
export function toggle(title, detail, isOn, change) {
  const control = el('input', {
    type: 'checkbox', role: 'switch', checked: isOn,
    onchange() {
      change(this.checked);
    },
  });
  return el(
    'label', { class: 'toggle' },
    el('span', { class: 'texts' }, el('span', {}, title), el('span', { class: 'caption' }, detail)), control,
    el('span', { class: 'track', 'aria-hidden': 'true' }));
}
