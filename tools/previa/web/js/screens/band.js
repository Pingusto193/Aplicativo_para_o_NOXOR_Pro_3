import { el, pause } from '../dom.js';
import { progressLine } from '../effects.js';
import { battery, icon } from '../icons.js';
import { button, card, closeCard, infoRow, statusLabel, toggle } from '../pieces.js';
import { reveal } from '../reveal.js';
import { rolling } from '../rolling.js';
import { ask, push, screen } from '../stage.js';
import { connectBand, onBand, presentation, setBand, synchronize } from '../store.js';
import { compatibilityCard } from './connect.js';
import { liveSheet } from './live.js';
import { appOnly } from './app-only.js';

/** O que dá para fazer com a pulseira agora. */
const situation = (band) => ({
  none: 'none', away: 'away', paused: 'paused', connecting: 'busy', identifying: 'busy', syncing: 'busy',
}[band.kind] ?? 'connected');

/** Tudo sobre a pulseira em uma tela: situação, ações, relógio, informações e histórico. */
export const bandScreen = (connect) => (options) => {
  const actions = reveal(el('div', { class: 'stack-small' }));
  const details = el('div', { class: 'content-part' });
  const node = screen({ title: 'Pulseira', isLarge: false, ...options }, statusCard(connect), actions, details);
  let shown = null;
  let hadBand = null;
  onBand(node, (band) => {
    const next = situation(band);
    if (next !== shown) actions.replaceChildren(...actionsFor(next, connect));
    shown = next;
    const hasBand = next !== 'none';
    if (hasBand !== hadBand) details.replaceChildren(...detailsFor(band, node));
    hadBand = hasBand;
  });
  return node;
};

// ---- Situação ----

function statusCard(connect) {
  const name = el('b', { class: 'band-name' });
  const status = el('div', {});
  const note = el('span', { class: 'note' });
  const symbol = el('span', {});
  const level = rolling('');
  const age = el('span', { class: 'caption' });
  const charge = el('div', { class: 'band-battery', 'aria-label': 'Bateria' }, el('span', { class: 'with-icon' }, symbol, level), age);
  const line = progressLine();
  const first = button('Conectar pulseira', connect, { id: 'conectar-pulseira' });
  const node = card(
    el('div', { class: 'between is-top' }, el('div', { class: 'stack-tiny is-open' }, name, status, note), charge), line, first);
  let shown = null;
  return onBand(node, (band) => {
    const now = presentation(band);
    name.textContent = band.name ?? 'Nenhuma pulseira';
    if (now.title !== shown) {
      status.replaceChildren(statusLabel({ ...now, text: now.title }));
      shown = now.title;
    }
    note.textContent = now.detail;
    charge.hidden = band.battery === undefined;
    if (band.battery !== undefined) {
      symbol.replaceChildren(battery(band.battery));
      level.setText(`${band.battery}%`);
      age.textContent = band.lastSync ?? 'agora';
    }
    line.hidden = now.progress === undefined;
    if (now.progress !== undefined) line.setLevel(now.progress);
    first.hidden = band.kind !== 'none';
  });
}

// ---- Ações ----

function actionsFor(now, connect) {
  const secondary = (title, action, options) => button(title, action, { kind: 'secondary', ...options });
  const disconnect = secondary('Desconectar', () => setBand({ kind: 'paused', progress: undefined, category: undefined }));
  const pair = () => el('div', { class: 'pair' }, secondary('Medir FC', liveSheet), findButton());
  return {
    none: () => [],
    away: () => [secondary('Buscar pulseira', connect)],
    paused: () => [button('Conectar de novo', connectBand)],
    connected: () => [button('Sincronizar agora', synchronize, { id: 'sincronizar' }), pair(), disconnect],
    busy: () => {
      const busy = button('Sincronizando…', () => {}, { id: 'sincronizar' });
      busy.setBusy(true, 'Sincronizando…');
      return [busy, pair(), disconnect];
    },
  }[now]();
}

/** A pulseira de verdade vibraria. Aqui só o botão mostra. */
function findButton() {
  const node = button('Encontrar', async () => {
    const wave = el('span', { class: 'works' }, icon('radio'));
    node.disabled = true;
    node.replaceChildren(wave, el('span', {}, 'Vibrando…'));
    await pause(2200);
    node.disabled = false;
    node.replaceChildren(el('span', { class: 'fades' }, 'Encontrar'));
  }, { kind: 'secondary' });
  return node;
}

// ---- Relógio, informações e histórico ----

function detailsFor(band, node) {
  const link = (symbol, title, detail) => el(
    'button', { type: 'button', class: 'row', onclick: () => push(node, appOnly(title, detail)) },
    icon(symbol), el('span', { class: 'name' }, title), icon('forward', { class: 'more' }));
  const links = reveal(el(
    'div', { class: 'list' },
    link('history', 'Histórico de sincronizações', 'Mostra o que cada leitura da pulseira trouxe e o que falhou.'),
    link('stethoscope', 'Diagnóstico Bluetooth', 'Mostra os serviços, as respostas e o teste guiado da pulseira.')));
  if (situation(band) === 'none') return [links];
  return [
    card(toggle(
      'Acertar o relógio da pulseira', 'A cada conexão, com a hora deste iPhone. Garante o horário certo das medições.',
      band.allowsClock === true, (allowsClock) => setBand({ allowsClock }))),
    informationCard(band), ...(band.verdict ? [compatibilityCard()] : []), links,
    el('button', { type: 'button', class: 'plain is-critical press', onclick: forget }, 'Esquecer pulseira'),
  ];
}

function informationCard(band) {
  const last = infoRow('Última sincronização', band.lastSync ?? 'Nunca');
  onBand(last, (now) => { last.lastElementChild.textContent = now.lastSync ?? 'Nunca'; });
  return closeCard(
    el('h3', { class: 'section' }, 'Informações'), infoRow('Nome anunciado', 'Pulseira simulada'),
    el('div', { class: 'info-long' }, el('span', {}, 'Identificador'), el('code', {}, '00000000-0000-4000-8000-00000000DE50')),
    infoRow('Hardware', 'SIMULADA_V1.0'), infoRow('Firmware', 'SIMULADA_1.00.00'), last);
}

function forget() {
  ask({
    title: 'Esquecer esta pulseira?',
    message: 'O app deixa de se conectar a ela. O seu histórico continua guardado neste iPhone.',
    action: 'Esquecer', run: () => setBand({
      kind: 'none', name: undefined, battery: undefined, lastSync: undefined, allowsClock: null, verdict: false,
    }),
  });
}
