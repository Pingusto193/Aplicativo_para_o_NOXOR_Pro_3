import { set, svg } from '../dom.js';
import { cascade, motion } from '../motion.js';
import { grouped } from '../text.js';
import { split } from './geometry.js';
import { column, dayLabels, guide, nearest, plot, valueAxis, valueTicks } from './plot.js';

/** Gráficos de um dia só: a curva de uma medição e os passos de cada hora. */

const isCurve = (metric) => metric === 'heart_rate' || metric === 'hrv';

function domain(metric, samples) {
  const low = Math.min(...samples.map((sample) => sample[3] ?? sample[1]));
  const high = Math.max(...samples.map((sample) => sample[4] ?? sample[1]));
  if (metric === 'spo2') return [Math.min(low - 1, 90), 100];
  if (metric === 'stress') return [0, 100];
  const padding = Math.max(4, (high - low) * 0.12);
  return [Math.max(0, low - padding), high + padding];
}

/** Centro do intervalo medido, em minutos do dia. */
const middle = (metric, sample) => (metric === 'heart_rate' ? sample[0] : sample[0] + (sample[2] ?? 0) / 2);

export function dayCurve({ metric, samples, color, label, select }) {
  const height = 190;
  const bottom = height - 20;
  const labelWidth = 36;
  const [low, high] = domain(metric, samples);
  const y = (value) => bottom - ((value - low) / (high - low)) * (bottom - 6);

  return plot({
    height, label, timing: isCurve(metric) ? motion.draw : motion.queue,
    build(width) {
      const inner = width - labelWidth;
      const x = (sample) => (middle(metric, sample) / 1440) * inner;
      const line = guide(6, bottom);
      const marks = isCurve(metric)
        ? curveMarks(metric, samples, x, y, color, inner, height)
        : barMarks(metric, samples, x, y, color);
      let selected = null;
      return {
        nodes: [
          ...valueAxis(valueTicks('number', [low, high]), { y, width, labelWidth, format: grouped }),
          ...dayLabels(inner, height - 4), line, ...marks.nodes,
        ],
        draw: marks.draw,
        inspect(place) {
          const next = place && nearest(samples, ((place.x * width) / inner) * 1440, (sample) => middle(metric, sample));
          if (next === selected) return;
          selected = next;
          line.moveTo(next ? x(next) : null);
          select(next);
        },
      };
    },
  }).readsTouch();
}

/** A linha se interrompe onde a pulseira não mediu, e se abre da esquerda para a direita. */
function curveMarks(metric, samples, x, y, color, width, height) {
  const id = `cortina-${metric}-${Math.random().toString(36).slice(2, 8)}`;
  const curtain = svg('rect', { x: -12, y: -12, height: height + 24 });
  const pieces = split(samples, metric === 'heart_rate' ? 45 : 130, (sample) => sample[0]).flatMap((part) => [
    svg('polyline', {
      class: 'trace', stroke: color, points: part.map((sample) => `${x(sample)},${y(sample[1])}`).join(' '),
    }),
    ...(metric === 'hrv' || part.length === 1
      ? part.map((sample) => svg('circle', { cx: x(sample), cy: y(sample[1]), r: 3.5, fill: color })) : []),
  ]);
  return {
    nodes: [svg('clipPath', { id }, curtain), svg('g', { 'clip-path': `url(#${id})` }, pieces)],
    draw: (progress) => curtain.setAttribute('width', (width + 24) * progress),
  };
}

/** Faixas por hora (SpO₂) ou barras de meia hora (estresse), crescendo em fila. */
function barMarks(metric, samples, x, y, color) {
  const isRange = metric === 'spo2';
  const bars = samples.map((sample) => {
    const top = y(isRange ? (sample[4] ?? sample[1]) + 0.2 : sample[1]);
    const base = y(isRange ? (sample[3] ?? sample[1]) - 0.2 : 0);
    const node = isRange
      ? svg('rect', { x: x(sample) - 3.5, width: 7, rx: 3.5, fill: color }) : svg('path', { fill: color });
    return { node, top, base, x: x(sample) };
  });
  return {
    nodes: bars.map((bar) => bar.node),
    draw(progress) {
      bars.forEach((bar, index) => {
        const reach = (bar.base - bar.top) * Math.max(0, cascade(progress, index, bars.length));
        if (isRange) set(bar.node, { y: bar.base - reach, height: reach });
        else bar.node.setAttribute('d', reach > 0 ? column(bar.x, bar.base - reach, bar.base, 4, 2) : '');
      });
    },
  };
}

/** Passos por hora. O toque não lê o que ainda não aconteceu. */
export function hourlySteps({ hourly, lastHour, select }) {
  const height = 150;
  const bottom = height - 20;
  const labelWidth = 42;
  const high = Math.max(500, ...hourly);
  const y = (value) => bottom - (value / high) * (bottom - 6);

  return plot({
    height, label: 'Passos por hora', timing: motion.queue,
    build(width) {
      const inner = width - labelWidth;
      const bars = hourly.map(() => svg('path', { class: 'mark', fill: 'var(--activity)' }));
      let selected = null;
      return {
        nodes: [
          ...valueAxis(valueTicks('number', [0, high]), { y, width, labelWidth, format: grouped }),
          ...dayLabels(inner, height - 4), ...bars,
        ],
        draw(progress) {
          bars.forEach((bar, hour) => {
            const reach = (bottom - y(hourly[hour])) * Math.max(0, cascade(progress, Math.min(hour, lastHour), lastHour + 1));
            bar.setAttribute('d', reach > 0 ? column(((hour + 0.5) / 24) * inner, bottom - reach, bottom, 8) : '');
          });
        },
        inspect(place) {
          const next = place && Math.min(lastHour, Math.max(0, Math.floor(((place.x * width) / inner) * 24)));
          if (next === selected) return;
          selected = next;
          bars.forEach((bar, hour) => bar.classList.toggle('is-dimmed', next !== null && hour !== next));
          select(next);
        },
      };
    },
  }).readsTouch();
}
