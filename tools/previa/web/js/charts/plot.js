import { el, svg } from '../dom.js';
import { animate } from '../motion.js';
import { draws } from '../reveal.js';
import { touchable } from './touch.js';

/** O que os gráficos têm em comum: a área de desenho, os eixos e as colunas. */

/**
 * Área de desenho que conhece a própria largura. `build(width)` monta as peças e devolve como desenhá-las:
 * `draw(progress)`, de 0 a 1, e, quando o gráfico responde ao toque, `inspect(posição)`.
 */
export function plot({ height, timing, label, build }) {
  const surface = svg('svg', { height, role: label ? 'img' : undefined, 'aria-label': label });
  if (!label) surface.setAttribute('aria-hidden', 'true');
  const node = el('div', { class: 'plot', style: { height: `${height}px` } }, surface);
  let parts = null;
  let width = 0;
  let progress = 0;
  let stop = () => {};

  const paint = (value) => {
    progress = value;
    parts?.draw(value);
  };
  new ResizeObserver(([entry]) => {
    const next = Math.round(entry.contentRect.width);
    if (next === 0 || next === width) return;
    width = next;
    surface.setAttribute('viewBox', `0 0 ${width} ${height}`);
    parts = build(width);
    surface.replaceChildren(...parts.nodes);
    parts.draw(progress);
  }).observe(node);

  draws(node, {
    play() {
      stop();
      stop = animate(timing, paint);
    },
    reset() {
      stop();
      paint(0);
    },
  });
  node.readsTouch = () => touchable(node, (place) => parts?.inspect?.(place));
  return node;
}

const roundSteps = {
  /** 1, 2, 5, 10, 20, 50… */
  number: [0, 1, 2, 3, 4, 5, 6].flatMap((power) => [1, 2, 5].map((digit) => digit * 10 ** power)),
  /** Minutos, marcados em horas cheias. */
  hours: [60, 120, 180, 240, 360, 720],
};

/** Poucas marcas, sempre redondas na unidade que aparece escrita. */
export function valueTicks(kind, [low, high], limit = 4) {
  for (const step of roundSteps[kind]) {
    const first = Math.ceil(low / step);
    const last = Math.floor(high / step);
    if (first <= last && last - first < limit) {
      return Array.from({ length: last - first + 1 }, (_, index) => (first + index) * step);
    }
  }
  return [];
}

/** Linhas discretas com o valor à direita. `y` converte o valor em altura. */
export function valueAxis(ticks, { y, width, labelWidth, format }) {
  return ticks.flatMap((tick) => [
    svg('line', { class: 'grid-line', x1: 0, x2: width - labelWidth, y1: y(tick), y2: y(tick) }),
    svg('text', { class: 'axis', x: width - labelWidth + 6, y: y(tick) + 4 }, format(tick)),
  ]);
}

/** Nomes embaixo do gráfico; `anchor` diz se o texto começa, termina ou se centra na marca. */
export function baseLabel(text, x, y, anchor = 'middle') {
  return svg('text', { class: 'axis', x, y, 'text-anchor': anchor }, text);
}

/** Eixo das 24 horas, marcado de seis em seis. */
export function dayLabels(width, y) {
  return [0, 6, 12, 18, 24].map((hour, index) =>
    baseLabel(`${hour}h`, (hour / 24) * width, y, ['start', 'middle', 'middle', 'middle', 'end'][index]));
}

/** Coluna com o topo arredondado e a base reta. */
export function column(center, top, bottom, width, radius = 4) {
  const corner = Math.min(radius, width / 2, Math.max(0, bottom - top));
  const left = center - width / 2;
  return `M${left} ${bottom}V${top + corner}q0 ${-corner} ${corner} ${-corner}h${width - 2 * corner}`
    + `q${corner} 0 ${corner} ${corner}V${bottom}Z`;
}

/** Fio vertical que acompanha a leitura. */
export function guide(top, bottom) {
  const line = svg('line', { class: 'guide', y1: top, y2: bottom, hidden: true });
  line.moveTo = (x) => {
    line.toggleAttribute('hidden', x === null);
    if (x === null) return;
    line.setAttribute('x1', x);
    line.setAttribute('x2', x);
  };
  return line;
}

export function nearest(items, target, position) {
  return items.reduce(
    (best, item) => (Math.abs(position(item) - target) < Math.abs(position(best) - target) ? item : best), items[0]);
}
