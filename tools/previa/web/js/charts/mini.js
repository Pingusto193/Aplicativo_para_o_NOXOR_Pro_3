import { el, set, svg } from '../dom.js';
import { animate, cascade, motion } from '../motion.js';
import { draws } from '../reveal.js';
import { split } from './geometry.js';
import { plot } from './plot.js';

/** Minigráficos dos cartões, sem eixos: mostram a forma, não os valores. */

const average = (values) => values.reduce((total, value) => total + value, 0) / values.length;

/** Junta as medições em intervalos iguais e fica com a média de cada um. */
function averaged(samples, minutes) {
  const slots = new Map();
  for (const [minute, value] of samples) {
    const slot = Math.floor(minute / minutes);
    slots.set(slot, [...(slots.get(slot) ?? []), value]);
  }
  return [...slots].sort((a, b) => a[0] - b[0]).map(([slot, values]) => ({ slot, value: average(values) }));
}

/** Uma variação pequena continua parecendo pequena: a escala nunca é menor que `minimumSpan`. */
function scale(values, minimumSpan) {
  const low = Math.min(...values);
  const high = Math.max(...values);
  const span = Math.max(high - low, minimumSpan);
  const base = (low + high) / 2 - span / 2;
  return (value) => (value - base) / span;
}

/** Curva de um dia, em médias de 20 minutos. */
export function daySparkline(samples, color, minimumSpan, height = 38) {
  const points = averaged(samples, 20);
  const level = scale(points.map((point) => point.value), minimumSpan);
  return sparkline(
    split(points, 3, (point) => point.slot)
      .map((part) => part.map((point) => [(point.slot * 20) / 1440, level(point.value)])), color, height);
}

/** Um ponto por dia. Dias sem dado interrompem a linha. */
export function weekSparkline(points, color, minimumSpan) {
  const level = scale(points.map((point) => point.average), minimumSpan);
  return sparkline(
    split(points, 1, (point) => point.slot)
      .map((part) => part.map((point) => [point.slot / 6, level(point.average)])), color, 38);
}

/** Linha simples de um período inteiro, como a da FC de repouso. */
export function trend(points, { first, last }, color) {
  const level = scale(points.map(([, value]) => value), 8);
  return sparkline([points.map(([day, value]) => [(day - first) / Math.max(1, last - first), level(value)])], color, 64);
}

/** Linha que se traça da esquerda para a direita, com um ponto na ponta que anda junto. */
function sparkline(segments, color, height) {
  const inset = 4;
  return plot({
    height, timing: motion.draw,
    build(width) {
      const place = ([x, y]) => [inset + x * (width - 2 * inset), height - inset - y * (height - 2 * inset)];
      const line = svg('path', { class: 'trace', stroke: color });
      const ring = svg('circle', { r: 6, fill: 'var(--surface)' });
      const dot = svg('circle', { r: 4, fill: color });
      return {
        nodes: [line, ring, dot],
        draw(progress) {
          const visible = cut(segments, progress).map((part) => part.map(place));
          line.setAttribute('d', visible.map((part) => `M${part.map((point) => point.join(' ')).join('L')}`).join(''));
          const [cx, cy] = visible.at(-1)?.at(-1) ?? [-20, -20];
          set(ring, { cx, cy });
          set(dot, { cx, cy });
        },
      };
    },
  });
}

/** A linha até onde já foi traçada, com o ponto de corte calculado entre as duas medições vizinhas. */
function cut(segments, progress) {
  if (progress <= 0) return [];
  const limit = Math.min(1, progress);
  return segments.flatMap((segment) => {
    const visible = segment.filter(([x]) => x <= limit);
    const before = visible.at(-1);
    if (!before) return [];
    const after = segment[visible.length];
    if (after) {
      const share = (limit - before[0]) / (after[0] - before[0]);
      visible.push([limit, before[1] + (after[1] - before[1]) * share]);
    }
    return [visible];
  });
}

function miniBars(bars, [low, high], color, height) {
  const width = 4;
  return plot({
    height, timing: motion.queue,
    build(total) {
      const y = (value) => height * (1 - (Math.min(high, Math.max(low, value)) - low) / (high - low));
      const nodes = bars.map((bar) => svg('rect', { x: bar.position * total - width / 2, width, rx: width / 2, fill: color }));
      return {
        nodes,
        draw(progress) {
          bars.forEach((bar, index) => {
            const full = Math.max(width, y(bar.low) - y(bar.high));
            const base = Math.min(y(bar.high), height - full) + full;
            const reach = full * Math.max(0, cascade(progress, index, bars.length));
            set(nodes[index], { y: base - reach, height: reach });
          });
        },
      };
    },
  });
}

export function oxygenBars(samples, height = 52) {
  const bars = samples.map(([minute, value, , low = value, high = value]) => ({ position: (minute + 30) / 1440, low, high }));
  return miniBars(bars, [88, 100], 'var(--oxygen)', height);
}

export function stressBars(samples, height = 38) {
  const bars = averaged(samples, 60).map(({ slot, value }) => ({ position: (slot + 0.5) / 24, low: 0, high: value }));
  return miniBars(bars, [0, 100], 'var(--stress)', height);
}

/** Mínima, média e máxima de cada período, em miniatura. Cada faixa se abre a partir da média. */
export function miniRanges({ buckets, first, last, size }, color) {
  const height = 56;
  const days = last - first + 1;
  const low = Math.min(...buckets.map((bucket) => bucket.minimum));
  const span = Math.max(1, Math.max(...buckets.map((bucket) => bucket.maximum)) - low);
  const y = (value) => height * (1 - (value - low) / span);
  return plot({
    height, timing: motion.queue,
    build(total) {
      const slot = (total / days) * { day: 1, week: 7, month: 30.4 }[size];
      const width = Math.min(8, Math.max(2, slot * 0.6));
      const marks = buckets.map((bucket) => {
        const x = ((bucket.position - first + 0.5) / days) * total;
        // A menor faixa visível é um ponto, que não pode sair pela base.
        const full = Math.max(width, y(bucket.minimum) - y(bucket.maximum));
        const top = Math.min(y(bucket.maximum), height - full);
        return {
          middle: y(bucket.average), top, bottom: top + full,
          band: svg('rect', { x: x - width / 2, width, rx: width / 2, fill: color, opacity: 0.32 }),
          dot: svg('circle', { cx: x, cy: y(bucket.average), fill: color }),
        };
      });
      return {
        nodes: marks.flatMap((mark) => [mark.band, mark.dot]),
        draw(progress) {
          marks.forEach(({ middle, top, bottom, band, dot }, index) => {
            const growth = Math.max(0, cascade(progress, index, marks.length));
            set(band, { y: middle + (top - middle) * growth, height: Math.max(0, (bottom - top) * growth) });
            dot.setAttribute('r', (Math.max(3, width * 0.8) * growth) / 2);
          });
        },
      };
    },
  });
}

/** Progresso até a meta. O trilho é um tom mais fraco da mesma cor. */
export function goalRing(fraction, color, size, width) {
  const radius = (size - width) / 2;
  const turn = 2 * Math.PI * radius;
  const shared = { cx: size / 2, cy: size / 2, r: radius, fill: 'none', stroke: color, 'stroke-width': width };
  const arc = svg('circle', {
    ...shared, 'stroke-linecap': 'round', transform: `rotate(-90 ${size / 2} ${size / 2})`, 'stroke-dasharray': `0 ${turn}`,
  });
  const node = svg(
    'svg', { class: 'goal-ring', width: size, height: size, viewBox: `0 0 ${size} ${size}`, 'aria-hidden': 'true' },
    svg('circle', { ...shared, opacity: 0.2 }), arc);
  let level = Math.min(1, Math.max(0, fraction));
  let shown = 0;
  let stop = () => {};
  const paint = (value) => {
    shown = value;
    // Sem passos, a ponta redonda deixaria um ponto no alto do anel.
    set(arc, { 'stroke-dasharray': `${Math.max(0, value) * turn} ${turn}`, opacity: value > 0 ? 1 : 0 });
  };
  const moveTo = (target, timing) => {
    const from = shown;
    stop();
    stop = animate(timing, (progress) => paint(from + (target - from) * progress));
  };
  paint(0);
  draws(node, {
    play: () => moveTo(level, motion.draw),
    reset() {
      stop();
      paint(0);
    },
  });
  node.setLevel = (next) => {
    level = Math.min(1, Math.max(0, next));
    moveTo(level, motion.grow);
  };
  return node;
}

/** Quanto já foi reunido de um total: enche uma vez e para. */
export function levelBar(fraction, color = 'var(--accent)') {
  const level = el('span', { style: { background: color, width: '0%' } });
  const node = el('div', { class: 'level-bar', 'aria-hidden': 'true' }, level);
  const fill = (progress) => {
    level.style.width = `${Math.min(1, Math.max(0, fraction)) * progress * 100}%`;
  };
  return draws(node, { play: () => animate(motion.grow, fill), reset: () => fill(0) });
}

/** Um sinal contra a faixa habitual da própria pessoa. O marcador parte do centro e corre até o valor. */
export function baselineGauge({ value, low, high, center }, color) {
  return plot({
    height: 16, timing: motion.grow,
    build(width) {
      // Metade da largura mostra a faixa habitual; valores extremos encostam na borda.
      const reach = (high - low) * 1.2;
      const x = (number) => 7 + (width - 14) * Math.min(1, Math.max(0, (number - center + reach) / (reach * 2)));
      const middle = (x(low) + x(high)) / 2;
      const bar = { y: 5, height: 6, rx: 3 };
      const band = svg('rect', { ...bar, fill: color, opacity: 0.4 });
      const ring = svg('circle', { cy: 8, r: 7, fill: 'var(--surface)' });
      const dot = svg('circle', { cy: 8, r: 5, fill: color });
      return {
        nodes: [svg('rect', { ...bar, x: 0, width, fill: 'var(--raised)' }), band, ring, dot],
        draw(progress) {
          const reached = Math.max(0, (x(high) - x(low)) * progress);
          const cx = middle + (x(value) - middle) * progress;
          set(band, { x: middle - reached / 2, width: reached });
          ring.setAttribute('cx', cx);
          dot.setAttribute('cx', cx);
        },
      };
    },
  });
}

/** Barra fina com a divisão da noite entre os estágios. Os números ficam na lista ao lado dela. */
export function stageBar(stages) {
  const parts = ['deep', 'rem', 'light', 'awake'].filter((stage) => stages[stage] > 0);
  const node = el(
    'div', { class: 'stage-bar', 'aria-hidden': 'true' },
    parts.map((stage) => el('span', { style: { 'flex-grow': stages[stage], background: `var(--stage-${stage})` } })));
  const open = (progress) => {
    node.style.clipPath = `inset(0 ${(1 - progress) * 100}% 0 0)`;
  };
  open(0);
  return draws(node, { play: () => animate(motion.draw, open), reset: () => open(0) });
}
