import { dayCurve } from '../charts/day.js';
import { historyChart } from '../charts/history.js';
import { trend } from '../charts/mini.js';
import { el } from '../dom.js';
import { metricComparison, metrics, periodOptions, rangeText } from '../metrics.js';
import {
  card, cardHeader, closeCard, comparisonText, divided, fact, facts, readout, segments, textButton,
} from '../pieces.js';
import { skeletonCards } from '../skeletons.js';
import { load, screen, valuesSheet } from '../stage.js';
import { store } from '../store.js';
import { clock, grouped } from '../text.js';

/** Detalhe de uma grandeza: gráfico interativo, resumo, comparação e a ficha da medição. */
export function metricScreen(metric, startingPeriod, options) {
  const holder = el('div', { class: 'content-part' });
  const show = (id) => holder.replaceChildren(...cards(metric, id).filter(Boolean));
  const node = screen(
    { title: metrics[metric].title, isLarge: false, ...options },
    segments('Período', periodOptions(store.catalog, { withToday: true }), startingPeriod, show), holder, about(metric));
  load(holder, [skeletonCards(190, 40)], () => cards(metric, startingPeriod));
  return node;
}

function cards(metric, id) {
  const history = store.data.metrics[metric][id];
  const period = store.catalog.periods[id];
  const isToday = id === 'today';
  return [
    chartCard(metric, history, period, isToday),
    history.average !== undefined && summaryCard(metric, history, period, isToday),
    metric === 'heart_rate' && restingCard(history, period, isToday),
  ];
}

function chartCard(metric, history, period, isToday) {
  const style = metrics[metric];
  if (history.average === undefined) {
    return card(cardHeader(style), el('p', { class: 'body-note' }, isToday
      ? 'A pulseira ainda não registrou esta medição hoje.' : 'Nenhum registro neste período.'));
  }
  const summary = {
    label: isToday ? 'Média de hoje' : `Média em ${period.title}`, value: grouped(history.average), unit: style.unit,
    detail: rangeText(history),
  };
  const reading = readout(summary);
  const range = ([, value, , low, high]) => (low !== undefined && low !== high
    ? `${grouped(low)} a ${grouped(high)}` : grouped(value));
  const chart = isToday
    ? dayCurve({
      metric, samples: history.samples, color: style.color, label: `${style.title} ao longo do dia`,
      select: (sample) => reading.update(sample ? { label: clock(sample[0]), value: range(sample), unit: style.unit } : summary),
    })
    : historyChart({
      series: history.series, style: 'ranges', color: style.color, label: `${style.title} em ${period.title}`, format: grouped,
      select: (bucket) => reading.update(bucket ? {
        label: bucket.label, value: grouped(bucket.average), unit: style.unit,
        detail: `de ${grouped(bucket.minimum)} a ${grouped(bucket.maximum)}`,
      } : summary),
    });
  const legend = isToday
    ? metric === 'spo2' && 'Barra: da mínima à máxima de cada hora.' : 'Barra: da mínima à máxima. Ponto: média.';
  const rows = () => (isToday
    ? history.samples.toReversed().map((sample) => ({ label: clock(sample[0]), value: style.withUnit(range(sample)) }))
    : history.series.buckets.toReversed().map((bucket) => ({
      label: bucket.label, value: style.withUnit(grouped(bucket.average)),
      detail: `${grouped(bucket.minimum)} a ${grouped(bucket.maximum)}`,
    })));
  return card(
    reading, chart, legend && el('p', { class: 'caption is-faint' }, legend),
    textButton('table', 'Ver valores', () => valuesSheet({ title: style.title, subtitle: period.title, rows: rows() })));
}

function summaryCard(metric, history, period, isToday) {
  const { unit } = metrics[metric];
  return card(
    facts(
      fact('Mínima', grouped(history.minimum), unit), fact('Máxima', grouped(history.maximum), unit),
      isToday ? fact('Medições', String(history.measurements)) : fact('Dias com dados', String(history.daysWithData))),
    divided(),
    comparisonText(history.comparison, metricComparison(metric, period), 'Sem dados suficientes para comparar'));
}

function restingCard({ resting, restingAverage, restingComparison, series }, period, isToday) {
  const isKnown = restingAverage !== undefined;
  return closeCard(
    readout({
      label: isToday ? 'FC de repouso' : 'FC de repouso, média', value: isKnown ? grouped(restingAverage) : '–',
      unit: isKnown ? 'bpm' : '',
    }),
    resting.length > 1 && trend(resting, series, 'var(--heart)'),
    restingComparison && comparisonText(restingComparison, metricComparison('heart_rate', period), ''),
    el('p', { class: 'caption is-faint' }, isKnown
      ? 'Calculada pelo app: os 10% mais baixos dos batimentos durante o sono.'
      : 'Precisa de ao menos 6 medições durante o sono ou entre 0h e 6h.'));
}

/** Ficha técnica resumida: de onde vem, o quanto confiar. */
function about(metric) {
  return closeCard(
    el('h3', { class: 'section' }, 'Sobre esta medição'),
    store.catalog.descriptors[metric].map(({ label, text }) => el(
      'div', { class: 'about-fact' }, el('span', { class: 'caption is-faint' }, label), el('p', {}, text))));
}
