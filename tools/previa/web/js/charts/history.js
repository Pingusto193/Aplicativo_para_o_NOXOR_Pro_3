import { el, set, svg } from '../dom.js';
import { cascade, motion } from '../motion.js';
import { legendKey } from '../pieces.js';
import { clock } from '../text.js';
import { baseLabel, column, guide, nearest, plot, valueAxis, valueTicks } from './plot.js';

const axisWidth = 40;
const daysIn = { day: 1, week: 7, month: 30.4 };

function dashedLegend(text) {
  return el('p', { class: 'legend-line' }, legendKey('dashes', 'var(--secondary)'), text);
}

/** A escala vertical: totais partem do zero; faixas só ganham uma folga. */
function domain({ series, style, goal }) {
  const { buckets } = series;
  if (style === 'bars') {
    return [0, Math.max(1, Math.max(1, ...buckets.map((bucket) => bucket.average), goal?.value ?? 0) * 1.08)];
  }
  const low = Math.min(...buckets.map((bucket) => bucket.minimum));
  const high = Math.max(...buckets.map((bucket) => bucket.maximum));
  const padding = Math.max(2, (high - low) * 0.1);
  return [low - padding, high + padding];
}

/**
 * Evolução por dia, semana ou mês, com leitura por toque.
 * `bars`: totais que partem do zero, com linha de meta. `ranges`: de mínima a máxima, com a média em destaque.
 */
export function historyChart(options) {
  const { series, style, color, goal, label, format, axis = 'number', axisFormat = format, select } = options;
  const height = 190;
  const bottom = height - 20;
  const [low, high] = domain(options);
  const y = (value) => bottom - ((value - low) / (high - low)) * (bottom - 6);

  const chart = plot({
    height, timing: motion.queue, label,
    build(width) {
      const inner = width - axisWidth;
      const first = series.first - 0.6;
      const x = (position) => ((position - first) / (series.last + 0.6 - first)) * inner;
      const slot = (inner / (series.last - series.first + 1)) * daysIn[series.size];
      const thickness = Math.min(22, Math.max(3, slot * 0.62));
      const line = guide(6, bottom);
      const marks = series.buckets.map((bucket) => (style === 'bars'
        ? barMark(x(bucket.position), y(bucket.average), y(0), thickness, color)
        : rangeMark(x(bucket.position), y(bucket.maximum), y(bucket.minimum), y(bucket.average), thickness, color)));
      let selected = null;
      const isWide = series.days > 10;
      return {
        nodes: [
          ...valueAxis(valueTicks(axis, [low, high]), { y, width, labelWidth: axisWidth, format: axisFormat }),
          ...series.ticks.map((tick, index) => {
            const isLast = index === series.ticks.length - 1;
            const anchor = series.size !== 'day' ? 'start' : isWide && isLast ? 'end' : 'middle';
            return baseLabel(tick.label, x(tick.position), height - 4, anchor);
          }),
          line,
          ...marks.map((mark) => mark.node),
          goal && svg('line', { class: 'dashed', x1: 0, x2: inner, y1: y(goal.value), y2: y(goal.value) }),
        ].filter(Boolean),
        draw(progress) {
          marks.forEach((mark, index) => mark.grow(cascade(progress, index, marks.length)));
        },
        inspect(place) {
          const next = place && nearest(
            series.buckets, first + ((place.x * width) / inner) * (series.last + 0.6 - first), (bucket) => bucket.position);
          if (next === selected) return;
          selected = next;
          line.moveTo(next ? x(next.position) : null);
          marks.forEach((mark, index) => {
            mark.node.classList.toggle('is-dimmed', next !== null && series.buckets[index] !== next);
          });
          select(next);
        },
      };
    },
  }).readsTouch();
  return el('div', { class: 'chart-with-legend' }, chart, goal && dashedLegend(goal.label));
}

function barMark(x, top, base, width, color) {
  const node = svg('path', { class: 'mark', fill: color });
  return {
    node,
    grow: (growth) => node.setAttribute('d', growth > 0 ? column(x, base - (base - top) * growth, base, width) : ''),
  };
}

/** A faixa se abre a partir da média, para os dois lados. */
function rangeMark(x, top, bottom, middle, width, color) {
  const band = svg('rect', { class: 'band', fill: color, x: x - Math.min(width, 12) / 2, width: Math.min(width, 12), rx: Math.min(width, 12) / 2 });
  const dot = svg('circle', { class: 'dot', fill: color, cx: x, cy: middle });
  return {
    node: svg('g', { class: 'mark range' }, band, dot),
    grow(growth) {
      const upper = middle - (middle - top) * growth;
      const lower = middle + (bottom - middle) * growth;
      set(band, { y: upper, height: Math.max(0, lower - upper) });
      dot.setAttribute('r', (Math.min(width, 9) / 2) * Math.max(0, growth));
    },
  };
}

/** Horários de dormir e acordar das últimas noites: cada barra vai de um ao outro. O eixo cresce para baixo. */
export function scheduleChart(regularity, highlighted) {
  const { nights, initials, first, averageStart, averageEnd } = regularity;
  const height = 200;
  const bottom = height - 20;
  const low = Math.min(...nights.map((night) => night.start)) - 40;
  const high = Math.max(...nights.map((night) => night.end)) + 40;
  const y = (minute) => 4 + ((minute - low) / (high - low)) * (bottom - 4);
  const hours = [];
  for (let minute = Math.ceil(low / 180) * 180; minute <= high; minute += 180) hours.push(minute);
  const averages = averageStart === undefined ? [] : [averageStart, averageEnd];

  return el(
    'div', { class: 'chart-with-legend' },
    plot({
      height, timing: motion.queue, label: 'Horários de dormir e acordar das últimas noites',
      build(width) {
        const inner = width - axisWidth;
        const x = (day) => ((day - first + 0.6) / (initials.length + 0.2)) * inner;
        const bars = nights.map((night) => svg('rect', {
          x: x(night.day) - 5, y: y(night.start), width: 10, rx: 5, fill: 'var(--sleep)',
          opacity: night.day === highlighted ? 1 : 0.5,
        }));
        return {
          nodes: [
            ...valueAxis(hours, { y, width, labelWidth: axisWidth, format: clock }),
            ...initials.map((initial, index) => baseLabel(initial, x(first + index), height - 4)),
            ...bars,
            ...averages.map((minute) => svg('line', { class: 'dashed', x1: 0, x2: inner, y1: y(minute), y2: y(minute) })),
          ],
          draw(progress) {
            bars.forEach((bar, index) => {
              const growth = Math.max(0, cascade(progress, index, bars.length));
              bar.setAttribute('height', (y(nights[index].end) - y(nights[index].start)) * growth);
            });
          },
        };
      },
    }),
    averages.length > 0 && dashedLegend(`Média: ${clock(averageStart)} às ${clock(averageEnd)}`));
}
