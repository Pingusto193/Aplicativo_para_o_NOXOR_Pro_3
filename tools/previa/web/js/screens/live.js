import { el, set, svg } from '../dom.js';
import { radar } from '../effects.js';
import { icon } from '../icons.js';
import { animate, isStill } from '../motion.js';
import { button, statusLabel } from '../pieces.js';
import { rolling } from '../rolling.js';
import { sheet } from '../stage.js';
import { store } from '../store.js';

/** Medição em tempo real. Os valores são os da pulseira simulada do app, não de uma pessoa. */
export function liveSheet() {
  let stop = () => {};
  sheet({ title: 'Frequência cardíaca', onclose: () => stop() }, () => {
    const isConnected = store.band.kind === 'completed' || store.band.kind === 'syncing';
    const heart = el('div', { class: 'live-heart' });
    const number = rolling('–', 'is-huge');
    const trail = liveTrail();
    const message = el('p', { class: 'body-note live-message', role: 'status' });
    const action = el('div', {});

    const say = (text) => message.replaceChildren(el('span', { class: 'fades' }, text));
    const rest = (title) => action.replaceChildren(button(title, begin, { id: 'iniciar-medicao' }));
    const begin = () => {
      const beat = beatingHeart();
      number.setText('–');
      trail.clear();
      heart.replaceChildren(radar({ symbol: 'heart', color: 'var(--heart)', size: 210, core: 96 }));
      say('Procurando o pulso. Leva alguns segundos.');
      stop = measure((value) => {
        if (!beat.isConnected) {
          heart.replaceChildren(beat);
          say('Medindo. Para sozinho em 2 minutos.');
        }
        beat.pump();
        number.setText(String(value));
        trail.add(value);
      }, () => {
        say(beat.isConnected ? 'Medição guardada no histórico.' : 'Nenhum valor confiável. Ajuste a pulseira e tente de novo.');
        if (!beat.isConnected) heart.replaceChildren(beat);
        rest('Medir de novo');
      });
      action.replaceChildren(button('Parar', () => stop(), { kind: 'secondary', id: 'parar-medicao' }));
    };

    heart.append(beatingHeart());
    say(isConnected ? 'Deixe a pulseira firme no pulso e o braço parado.' : 'Conecte a pulseira em Perfil para medir agora.');
    rest('Medir agora');
    action.firstElementChild.disabled = !isConnected;
    return el(
      'div', { class: 'live' }, statusLabel({ text: 'Valores simulados', symbol: 'masks', tone: 'caution' }), heart,
      el('div', { class: 'live-number', id: 'fc-ao-vivo' }, number, el('span', { class: 'unit' }, 'bpm')), trail, message, action);
  });
}

/** A mesma oscilação da pulseira simulada do app: entre 62 e 74 bpm, como um pulso em repouso. */
function measure(beat, finish) {
  const searching = 4;
  let count = 0;
  let timer = 0;
  const started = Date.now();
  const next = () => {
    if (Date.now() - started > 120_000) return end();
    const interval = 880 + Math.trunc(68 * Math.sin(count / 5)) + ((count * 37) % 23);
    if (count >= searching) beat(Math.floor(60_000 / interval));
    count += 1;
    timer = setTimeout(next, interval);
  };
  const end = () => {
    clearTimeout(timer);
    finish();
  };
  next();
  return end;
}

/** Coração que bate uma vez para cada batimento informado. Sem valor, fica parado. */
function beatingHeart() {
  const ring = el('span', { class: 'beat-ring' });
  const symbol = el('span', { class: 'beat-symbol' }, icon('heart'));
  const node = el('div', { class: 'beating', 'aria-hidden': 'true' }, ring, symbol);
  node.pump = () => {
    if (isStill()) return;
    // Aperta, solta e repica: as duas fases de um batimento.
    symbol.animate(
      { transform: ['scale(1)', 'scale(1.2)', 'scale(0.96)', 'scale(1.07)', 'scale(1)'], offset: [0, 0.21, 0.48, 0.69, 1] },
      { duration: 480, easing: 'ease-in-out' });
    ring.animate([{ transform: 'scale(0.45)', opacity: 0.55 }, { transform: 'scale(1)', opacity: 0 }], { duration: 600, easing: 'ease-out' });
  };
  return node;
}

/** Traço dos valores recentes. Cada valor novo entra pela direita e empurra os outros. */
function liveTrail() {
  const width = 320;
  const height = 64;
  const inset = 6;
  const line = svg('polyline', { class: 'trace', stroke: 'var(--heart)' });
  const dot = svg('circle', { r: 5, fill: 'var(--heart)', opacity: 0 });
  const node = el('div', { class: 'live-trail', 'aria-hidden': 'true' }, svg('svg', { viewBox: `0 0 ${width} ${height}` }, line, dot));
  let values = [];
  let shown = null;
  let halt = () => {};
  const paint = ({ count, base, span }) => {
    const last = count - 1;
    const points = [];
    for (const [index, value] of values.entries()) {
      if (index > last && index - 1 >= last) break;
      const share = Math.min(1, last - (index - 1));
      const level = index === 0 ? value : values[index - 1] + (value - values[index - 1]) * share;
      const x = Math.min(1, index / last);
      points.push([inset + x * (width - 2 * inset), height - inset - ((level - base) / span) * (height - 2 * inset)]);
    }
    line.setAttribute('points', points.map((point) => point.join(',')).join(' '));
    const [cx, cy] = points.at(-1);
    set(dot, { cx, cy, opacity: 1 });
  };
  node.add = (value) => {
    values.push(value);
    if (values.length > 60) {
      values = values.slice(-60);
      if (shown) shown.count -= 1;
    }
    if (values.length < 2) return;
    const low = Math.min(...values);
    const high = Math.max(...values);
    // Variações pequenas continuam parecendo pequenas.
    const span = Math.max(12, high - low);
    const target = { count: values.length, base: (low + high) / 2 - span / 2, span };
    const from = shown ?? { ...target, count: target.count - 0.99 };
    halt();
    halt = animate({ duration: 500, value: (progress) => progress * progress * (3 - 2 * progress) }, (progress) => {
      shown = Object.fromEntries(Object.keys(target).map((key) => [key, from[key] + (target[key] - from[key]) * progress]));
      paint(shown);
    });
  };
  node.clear = () => {
    halt();
    values = [];
    shown = null;
    line.setAttribute('points', '');
    dot.setAttribute('opacity', 0);
  };
  return node;
}
