import { svg } from '../dom.js';
import { dialHand, dialSweep } from './dial-pieces.js';
import { arcPath, dialGeometry, line, polar } from './geometry.js';

const bars = [
  [7, 0.35], [8, 0.8], [9, 0.45], [10, 0.3], [12, 0.65], [13, 0.4], [15, 0.3], [17, 0.55], [18, 1], [19, 0.6], [20, 0.3],
];
/** Até onde o ponteiro anda: o começo da noite. */
const lastMinute = 1290;

/**
 * O mostrador como desenho: a marca do app, na abertura e nas boas-vindas. Não tem número nem medida e não
 * representa dado algum. `draw` recebe o quanto já foi desenhado; `setWaiting` liga o cometa da espera.
 */
export function dayMark(size) {
  const dial = dialGeometry(size);
  const sweep = dialSweep(dial);
  const hand = dialHand(dial);
  const center = { cx: dial.radius, cy: dial.radius };
  const comet = svg('g', { class: 'skeleton-comet' }, Array.from({ length: 20 }, (_, piece) => svg('path', {
    d: arcPath(dial, -piece * 14 - 15, -piece * 14, dial.labelRadius), fill: 'none', stroke: 'var(--accent)',
    'stroke-width': 3, opacity: 0.9 * (1 - piece / 20),
  })));
  const node = svg(
    'svg', { class: 'day-mark', width: size, height: size, viewBox: `0 0 ${size} ${size}`, 'aria-hidden': 'true' },
    sweep.mask,
    svg('circle', { ...center, r: dial.sleepRadius, fill: 'none', stroke: 'var(--raised)', 'stroke-width': dial.sleepWidth }),
    Array.from({ length: 24 }, (_, hour) => {
      const [cx, cy] = polar(dial, hour * 60 + 30, dial.stepsBase);
      return svg('circle', { class: 'hour-base', cx, cy, r: 1.2, opacity: 0.6 });
    }),
    svg('g', { mask: sweep.reference }, marks(dial)), hand.node);
  node.draw = (progress) => {
    sweep.open(0, lastMinute * progress);
    hand.turnTo(lastMinute * progress);
    hand.node.setAttribute('opacity', progress > 0 ? 1 : 0);
  };
  node.setWaiting = (isWaiting) => (isWaiting ? node.append(comet) : comet.remove());
  node.draw(0);
  return node;
}

function marks(dial) {
  const round = { fill: 'none', 'stroke-linecap': 'round' };
  const steps = bars.map(([hour, height]) => svg('path', {
    ...round, stroke: 'var(--activity)', 'stroke-width': 6,
    d: line([dial.stepsBase, dial.stepsBase + (dial.stepsTop - dial.stepsBase) * height]
      .map((radius) => polar(dial, hour * 60 + 30, radius))),
  }));
  // Ondulação decorativa entre os dois raios da faixa cardíaca.
  const wave = Array.from({ length: 85 }, (_, index) => {
    const phase = ((index * 15) / 1440) * 2 * Math.PI;
    const height = 0.45 - 0.35 * Math.cos(phase) + 0.14 * Math.sin(phase * 7);
    return polar(dial, index * 15, dial.heartInner + (dial.heartOuter - dial.heartInner) * height);
  });
  return [
    svg('path', { ...round, d: arcPath(dial, 20, 420, dial.sleepRadius), stroke: 'var(--sleep)', 'stroke-width': dial.sleepWidth }),
    ...steps, svg('path', { class: 'trace', d: line(wave), stroke: 'var(--heart)' }),
  ];
}
