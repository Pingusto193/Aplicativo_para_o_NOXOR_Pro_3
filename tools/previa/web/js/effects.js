import { el, svg } from './dom.js';
import { icon } from './icons.js';
import { isStill } from './motion.js';

/** Ondas que se abrem a partir de um ponto, duas vezes, e param. Chamam o olho para algo que acabou de chegar. */
export function ripple(color, delay = 0) {
  const node = el('span', { class: 'ripple', 'aria-hidden': 'true', style: { color, '--ripple-delay': `${delay}ms` } });
  node.go = () => {
    node.classList.remove('is-out');
    void node.offsetWidth;
    node.classList.add('is-out');
  };
  node.rest = () => node.classList.remove('is-out');
  return node;
}

/** Espera do app: um cometa dá voltas pelas marcas de um mostrador. */
export function spinner(size = 20, color = 'var(--accent)') {
  const marks = size < 40 ? 12 : 24;
  const radius = size / 2;
  const width = Math.max(1.5, radius * 0.12);
  return svg(
    'svg',
    {
      class: 'spinner', width: size, height: size, viewBox: `0 0 ${size} ${size}`, role: 'img',
      'aria-label': 'Carregando', style: { color },
    },
    Array.from({ length: marks }, (_, mark) => {
      const angle = (mark / marks) * 2 * Math.PI - Math.PI / 2;
      const at = (distance) => [radius + Math.cos(angle) * distance, radius + Math.sin(angle) * distance];
      const [x1, y1] = at(radius * 0.62);
      const [x2, y2] = at(radius - width / 2);
      return svg('line', { x1, y1, x2, y2, 'stroke-width': width, style: { '--place': mark / marks } });
    }));
}

/** Progresso de uma leitura: a barra cresce sem saltos e um brilho mostra que ela continua andando. */
export function progressLine(fraction = 0) {
  const level = el('span', { class: 'shimmer' });
  const node = el('div', { class: 'progress-line', role: 'progressbar', 'aria-label': 'Progresso' }, level);
  node.setLevel = (next) => {
    level.style.width = `${Math.max(2, Math.min(1, next) * 100)}%`;
    node.setAttribute('aria-valuenow', Math.round(next * 100));
  };
  node.setLevel(fraction);
  return node;
}

/** O mesmo progresso em um anel pequeno, para caber ao lado de um texto. */
export function progressRing(size = 15) {
  const radius = size / 2 - 1.25;
  const turn = 2 * Math.PI * radius;
  const center = { cx: size / 2, cy: size / 2, r: radius, fill: 'none', 'stroke-width': 2.5 };
  const arc = svg('circle', {
    ...center, stroke: 'var(--accent)', 'stroke-linecap': 'round', 'stroke-dasharray': turn,
    'stroke-dashoffset': turn, transform: `rotate(-90 ${size / 2} ${size / 2})`, class: 'ring-arc',
  });
  const node = svg(
    'svg', { class: 'progress-ring pops', width: size, height: size, 'aria-hidden': 'true' },
    svg('circle', { ...center, stroke: 'color-mix(in srgb, var(--accent) 22%, transparent)' }), arc);
  node.setLevel = (fraction) => arc.setAttribute('stroke-dashoffset', turn * (1 - Math.max(0.02, fraction)));
  return node;
}

/** Ondas que saem da pulseira enquanto o rádio procura. Não indicam direção nem distância. */
export function radar({ symbol = 'band', color = 'var(--accent)', size = 190, core = 64 } = {}) {
  return el(
    'div', { class: 'radar', 'aria-hidden': 'true', style: { color, width: `${size}px`, height: `${size}px` } },
    [0, 1, 2].map((wave) => el('span', { class: 'wave', style: { '--wave': wave } })),
    el(
      'span', { class: 'core', style: { width: `${core}px`, height: `${core}px`, 'font-size': `${core * 0.46}px` } },
      icon(symbol)));
}

/**
 * O iPhone e a pulseira conversando: pontos andam entre os dois e, no fim, a linha se fecha.
 * `calling`: o iPhone chama; `receiving`: a pulseira manda o histórico; `done`: terminou.
 */
export function dataFlow() {
  const phone = el('span', { class: 'end' }, icon('phone'));
  const band = el('span', { class: 'end' }, icon('band'));
  const path = el('span', { class: 'path' });
  const node = el('div', { class: 'flow', 'aria-hidden': 'true' }, phone, path, band);
  let shown = null;
  node.setMode = (mode) => {
    if (mode === shown) return;
    phone.classList.toggle('is-lit', mode !== 'calling');
    band.classList.toggle('is-lit', mode !== 'receiving');
    node.classList.toggle('receives', mode === 'receiving');
    if (mode === 'done') {
      const wave = ripple('var(--positive)');
      path.replaceChildren(
        el('span', { class: 'closed' }), el('span', { class: 'tick pops' }, icon('check-circle'), wave));
      requestAnimationFrame(() => requestAnimationFrame(() => node.classList.add('is-closed')));
      wave.go();
    } else if (shown === null || shown === 'done') {
      node.classList.remove('is-closed');
      path.replaceChildren(...[0, 1, 2, 3, 4].map((dot) => el('span', { class: 'dot', style: { '--dot': dot } })));
    }
    shown = mode;
  };
  return node;
}

const papers = ['--activity', '--sleep', '--heart', '--variability', '--oxygen', '--accent'];
const between = (low, high) => low + Math.random() * (high - low);

/** Papel picado de quando a meta é cumprida. Cai uma vez e some. */
export function confetti(host) {
  if (isStill()) return;
  const canvas = el('canvas', { class: 'confetti', 'aria-hidden': 'true' });
  host.append(canvas);
  const { clientWidth: width, clientHeight: height } = canvas;
  const density = Math.min(2, devicePixelRatio);
  canvas.width = width * density;
  canvas.height = height * density;
  const context = canvas.getContext('2d');
  const style = getComputedStyle(host);
  const colors = papers.map((name) => style.getPropertyValue(name).trim());
  const pieces = Array.from({ length: 80 }, () => ({
    start: between(-0.08, 0.08), sideways: between(-0.42, 0.42), upward: between(0.25, 0.7), size: between(5, 10),
    spin: between(-9, 9), delay: between(0, 0.18), color: colors[Math.floor(Math.random() * colors.length)],
  }));
  const length = 2.6;
  let begin;
  const fall = (now) => {
    begin ??= now;
    const elapsed = (now - begin) / 1000;
    context.setTransform(density, 0, 0, density, 0, 0);
    context.clearRect(0, 0, width, height);
    for (const piece of pieces) {
      const time = elapsed - piece.delay;
      if (time <= 0) continue;
      const x = 0.5 + piece.start + piece.sideways * time * 0.8;
      const y = 0.3 - piece.upward * time + (0.7 * time * time) / 2;
      // O giro em torno do próprio eixo, visto de lado, encolhe a largura.
      const flip = Math.abs(Math.cos(piece.spin * time * 0.7)) * 0.8 + 0.2;
      context.save();
      // Some no último terço do caminho.
      context.globalAlpha = Math.min(1, Math.max(0, (length - time) / (length * 0.35)));
      context.translate(x * width, y * height);
      context.rotate(piece.spin * time);
      context.fillStyle = piece.color;
      context.fillRect((-piece.size * flip) / 2, -piece.size / 3, piece.size * flip, piece.size * 0.66);
      context.restore();
    }
    if (elapsed < length) requestAnimationFrame(fall);
    else canvas.remove();
  };
  requestAnimationFrame(fall);
}
