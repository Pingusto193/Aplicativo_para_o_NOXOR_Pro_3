import { arcPath, dialGeometry, polar } from './charts/geometry.js';
import { el, svg } from './dom.js';

/** Moldes do que está chegando: a forma do que vem, sem nenhum valor. */

const shape = (width, height) =>
  el('span', { class: 'shape', style: { width: width ? `${width}px` : '100%', height: `${height}px` } });

export function skeletonCards(...chartHeights) {
  return chartHeights.map((height) => el(
    'div', { class: 'card skeleton', role: 'status', 'aria-label': 'Carregando' },
    el('div', { class: 'shimmer shapes' }, shape(104, 12), shape(168, 26), shape(0, height))));
}

/** Molde da faixa de noites: colunas todas iguais, para não parecerem medições. */
export function skeletonStrip() {
  return el(
    'div', { class: 'shimmer skeleton-strip', 'aria-hidden': 'true' },
    Array.from({ length: 9 }, () => shape(0, 46)));
}

/** Molde da tela Hoje: o trilho do mostrador com um cometa dando a volta. */
export function skeletonDial() {
  const dial = dialGeometry(360);
  const tail = Array.from({ length: 24 }, (_, piece) => svg('path', {
    d: arcPath(dial, -piece * 14 - 15, -piece * 14, dial.sleepRadius), fill: 'none', stroke: 'var(--accent)',
    'stroke-width': dial.sleepWidth, opacity: 0.75 * (1 - piece / 24),
  }));
  const hours = Array.from({ length: 24 }, (_, hour) => {
    const [cx, cy] = polar(dial, hour * 60 + 30, dial.stepsBase);
    return svg('circle', { cx, cy, r: 1.2, fill: 'var(--tertiary)', opacity: 0.4 });
  });
  return el(
    'div', { class: 'dial-section', role: 'status', 'aria-label': 'Carregando o seu dia' },
    svg(
      'svg', { class: 'dial', viewBox: '0 0 360 360' },
      svg('circle', {
        cx: 180, cy: 180, r: dial.sleepRadius, fill: 'none', stroke: 'var(--raised)', 'stroke-width': dial.sleepWidth,
      }),
      hours, svg('g', { class: 'skeleton-comet' }, tail)),
    el('div', { class: 'shimmer dial-legend-shapes' }, shape(0, 30), shape(0, 30), shape(0, 30)));
}
