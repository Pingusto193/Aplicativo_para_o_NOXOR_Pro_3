import { el } from '../dom.js';
import { icon } from '../icons.js';
import { statusLabel } from '../pieces.js';
import { reveal } from '../reveal.js';
import { rolling } from '../rolling.js';
import { push, screen } from '../stage.js';
import { onBand, presentation, store } from '../store.js';
import { duration, grouped } from '../text.js';
import { aboutScreen } from './about.js';
import { appOnly } from './app-only.js';
import { bandScreen } from './band.js';
import { demoScreen } from './demo.js';
import { goalSheet } from './goals.js';

/** Perfil: a pessoa, a pulseira, a aparência e os dados. */
export function profileScreen({ refresh, connect, applyAppearance, changeScenario, leave, openPanel }) {
  const open = (make) => () => push(node, make);
  const { settings } = store;
  const node = screen(
    { title: 'Perfil' },
    group('Você', nameRow(refresh), row('target', 'Metas', {
      detail: `${grouped(settings.steps)} passos · ${duration(settings.sleepMinutes)}`, action: () => goalSheet(refresh), isPlain: true,
    })),
    group('Pulseira', bandRow(open(bandScreen(connect))),
      row('stethoscope', 'Diagnóstico Bluetooth', {
        action: open(appOnly('Diagnóstico', 'Mostra os serviços, as respostas e o teste guiado da pulseira.')),
      }),
      row('seal', 'Qualidade das medições', {
        action: open(appOnly('Qualidade das medições', 'Explica de onde vem cada medição e o quanto confiar nela.')),
      })),
    group('Aparência',
      choiceRow('contrast', 'Tema', { dark: 'Escuro', light: 'Claro', system: 'Igual ao iPhone' }, settings.appearance, (choice) => {
        settings.appearance = choice;
        applyAppearance();
      }),
      choiceRow('ruler', 'Distância', { kilometers: 'Quilômetros', miles: 'Milhas' }, settings.unit, (choice) => {
        settings.unit = choice;
        refresh();
      })),
    group('Seus dados',
      row('export', 'Exportar', { action: open(appOnly('Exportar', 'Gera um arquivo com o seu histórico, para guardar ou enviar.')) }),
      row('lock', 'Privacidade e armazenamento', {
        action: open(appOnly('Privacidade', 'Mostra o espaço ocupado, o backup e o botão de apagar tudo.')),
      })),
    group(null,
      row('masks', 'Modo demonstração', { detail: store.scenario.title, action: open(demoScreen({ changeScenario, leave })), id: 'demonstracao' }),
      row('info', `Sobre o ${store.catalog.name}`, { detail: store.catalog.version, action: open(aboutScreen), id: 'sobre' })),
    // Em telas estreitas o painel não cabe ao lado e vira uma folha.
    el('div', { class: 'only-narrow' }, group('Prévia', row('gauge', 'Ajustes da prévia', { action: openPanel, id: 'ajustes-da-previa' }))));
  return node;
}

/** Lista nativa de ajustes. As linhas entram em fila, de cima para baixo. */
function group(title, ...rows) {
  return el('section', { class: 'group' }, title && el('h2', { class: 'list-header' }, title), el('div', { class: 'list' }, rows));
}

function row(symbol, title, { detail, action, id, isPlain }) {
  return reveal(el(
    'button', { type: 'button', class: 'row', id, onclick: action }, el('span', { class: 'bounces' }, icon(symbol)),
    el('span', { class: 'name' }, title), detail && el('span', { class: 'row-detail' }, detail), !isPlain && icon('forward', { class: 'more' })), 'slide');
}

function nameRow(refresh) {
  const input = el('input', {
    type: 'text', value: store.settings.name, placeholder: 'Como prefere ser chamado', autocomplete: 'off', maxlength: 24,
    oninput() { store.settings.name = this.value; },
    onkeydown: (event) => event.key === 'Enter' && input.blur(),
    onchange: refresh,
  });
  return reveal(el('label', { class: 'row is-name' }, el('span', {}, 'Nome'), input), 'slide');
}

function choiceRow(symbol, title, options, selected, choose) {
  const shown = el('span', {}, options[selected]);
  const control = el(
    'select', {
      'aria-label': title,
      onchange() {
        shown.textContent = options[this.value];
        choose(this.value);
      },
    },
    Object.entries(options).map(([value, text]) => el('option', { value, selected: value === selected }, text)));
  return reveal(el(
    'label', { class: 'row' }, el('span', { class: 'bounces' }, icon(symbol)), el('span', { class: 'name' }, title),
    el('span', { class: 'choice' }, shown, icon('choose')), control), 'slide');
}

function bandRow(open) {
  const name = el('span', {});
  const status = el('span', {});
  const level = rolling('');
  const node = reveal(el(
    'button', { type: 'button', class: 'row is-band', id: 'pulseira', onclick: open }, el('span', { class: 'bounces' }, icon('band')),
    el('span', { class: 'stack-tiny' }, name, status), el('span', { class: 'row-detail' }, level), icon('forward', { class: 'more' })), 'slide');
  let shown = null;
  return onBand(node, (band) => {
    const now = presentation(band);
    name.textContent = band.name ?? 'Nenhuma pulseira';
    if (now.summary !== shown) status.replaceChildren(statusLabel({ ...now, text: now.summary }));
    shown = now.summary;
    level.hidden = band.battery === undefined;
    if (band.battery !== undefined) level.setText(`${band.battery}%`);
  });
}
