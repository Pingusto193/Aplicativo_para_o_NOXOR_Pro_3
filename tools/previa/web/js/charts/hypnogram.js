import { el, set, svg } from '../dom.js';
import { motion } from '../motion.js';
import { legendKey } from '../pieces.js';
import { clock, duration } from '../text.js';
import { baseLabel, plot } from './plot.js';

export const stageNames = { awake: 'Acordado', rem: 'REM', light: 'Leve', deep: 'Profundo' };
export const stageColor = (stage) => `var(--stage-${stage})`;
const lanes = ['awake', 'rem', 'light', 'deep'];
const laneHeight = 38;

/** Uma faixa por estágio, com o tempo na horizontal. Cada noite se desenha na ordem em que foi dormida. */
export function hypnogram(night) {
  const blocks = night.segments.map(([stage, start, minutes]) => ({ stage, start, minutes, end: start + minutes }));
  const reading = el('div', { class: 'block-reading' });
  const describe = (block) => reading.replaceChildren(...(block
    ? [
      legendKey('arc', stageColor(block.stage)),
      el('b', {}, `${stageNames[block.stage]}, ${duration(block.minutes)}`),
      el('span', {}, `${clock(block.start)} às ${clock(block.end)}`),
    ]
    : [el('span', { class: 'hint' }, 'Toque ou segure para ver cada trecho')]));
  describe(null);

  const total = lanes.map((stage) => `${stageNames[stage]}, ${duration(night.stages[stage])}`).join('; ');
  const drawing = plot({
    height: laneHeight * 4 + 20, timing: motion.draw,
    label: `Hipnograma. Das ${clock(night.start)} às ${clock(night.end)}. ${total}`,
    build: (width) => nightDrawing(night, blocks, width, describe),
  }).readsTouch();
  return el(
    'div', { class: 'hypnogram' }, reading,
    el('div', { class: 'lanes' }, el('div', { class: 'names', 'aria-hidden': 'true' }, lanes.map((stage) => el('span', {}, stageNames[stage]))), drawing));
}

function nightDrawing(night, blocks, width, describe) {
  const span = Math.max(1, night.inBedMinutes);
  const x = (minute) => ((minute - night.start) / span) * width;
  const middle = (stage) => (lanes.indexOf(stage) + 0.5) * laneHeight;
  const id = `noite-${Math.random().toString(36).slice(2, 8)}`;
  const curtain = svg('rect', { x: -12, y: -12, height: laneHeight * 4 + 24 });
  const cursor = svg('rect', { width: 1.5, fill: 'var(--secondary)' });
  const shapes = blocks.map((block) => {
    const size = Math.max(3, x(block.end) - x(block.start));
    return svg('rect', {
      class: 'mark', x: x(block.start), y: middle(block.stage) - 9, width: size, height: 18, rx: Math.min(5, size / 2),
      fill: stageColor(block.stage),
    });
  });
  // Ligações entre estágios vizinhos, para o olho seguir a noite.
  const links = blocks.slice(1).flatMap((next, index) => (blocks[index].end >= next.start
    ? [svg('line', { class: 'link', x1: x(next.start), x2: x(next.start), y1: middle(blocks[index].stage), y2: middle(next.stage) })]
    : []));
  const hours = [];
  for (let minute = Math.ceil(night.start / 120) * 120; minute <= night.end; minute += 120) {
    const place = (minute - night.start) / span;
    if (place > 0.03 && place < 0.97) hours.push(baseLabel(clock(minute), x(minute), laneHeight * 4 + 16));
  }
  let selected = null;
  return {
    nodes: [
      svg('clipPath', { id }, curtain),
      ...lanes.map((_, lane) => svg('line', { class: 'grid-line', x1: 0, x2: width, y1: (lane + 0.5) * laneHeight, y2: (lane + 0.5) * laneHeight })),
      svg('g', { 'clip-path': `url(#${id})` }, links, shapes), cursor, ...hours,
    ],
    draw(progress) {
      curtain.setAttribute('width', (width + 24) * progress);
      // O fio vai na frente do desenho e encolhe até sumir no fim.
      const height = progress > 0 && progress < 1 ? laneHeight * 4 * Math.min(1, (1 - progress) * 4) : 0;
      set(cursor, { x: width * progress - 0.75, y: laneHeight * 2 - height / 2, height });
    },
    inspect(place) {
      const minute = place && night.start + Math.floor(place.x * span);
      const next = place && (blocks.findLast((block) => block.start <= minute) ?? blocks[0]);
      if (next === selected) return;
      selected = next;
      shapes.forEach((shape, index) => shape.classList.toggle('is-dimmed', next !== null && blocks[index] !== next));
      describe(next);
    },
  };
}
