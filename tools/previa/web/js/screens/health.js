import { daySparkline, miniRanges, oxygenBars, stressBars } from '../charts/mini.js';
import { el } from '../dom.js';
import { metricComparison, metricOrder, metrics, periodOptions, rangeText } from '../metrics.js';
import { button, cardButton, cardHeader, closeCard, comparisonText, figure, segments } from '../pieces.js';
import { reveal } from '../reveal.js';
import { skeletonCards } from '../skeletons.js';
import { load, push, screen } from '../stage.js';
import { store } from '../store.js';
import { grouped } from '../text.js';
import { liveSheet } from './live.js';
import { metricScreen } from './metric.js';

/** Saúde: as quatro grandezas no período escolhido. Cada cartão se abre no detalhe. */
export function healthScreen() {
  const holder = el('div', { class: 'content-part' });
  let period = 'today';
  const make = () => metricOrder.map((metric) => {
    const node = cardButton(
      historyCard(metric, period), `${metrics[metric].title}. Abre o detalhe`,
      () => push(node, (options) => metricScreen(metric, period, options), node));
    return node;
  });
  const node = screen(
    { title: 'Saúde' },
    segments('Período', periodOptions(store.catalog, { withToday: true }), period, (id) => {
      period = id;
      holder.replaceChildren(...make());
    }),
    holder,
    reveal(button('Medir frequência cardíaca agora', liveSheet, { kind: 'secondary', id: 'medir-agora', symbol: 'heart-line' })));
  load(holder, [skeletonCards(56, 56, 56, 56)], make);
  return node;
}

function historyCard(metric, periodId) {
  const style = metrics[metric];
  const history = store.data.metrics[metric][periodId];
  const header = cardHeader(style, true);
  if (history.average === undefined) {
    return closeCard(header, el('p', { class: 'body-note is-faint' }, periodId === 'today' ? 'Sem registro hoje' : 'Sem registros neste período'));
  }
  return closeCard(
    header,
    el('div', { class: 'beside is-bottom' },
      el('div', { class: 'stack-tiny is-open' }, el('span', { class: 'caption' }, 'Média'), figure(grouped(history.average), style.unit),
        el('span', { class: 'caption' }, rangeText(history))),
      el('div', { class: 'side-chart' }, smallChart(metric, periodId, history))),
    comparisonText(
      history.comparison, metricComparison(metric, store.catalog.periods[periodId]), 'Sem dados suficientes para comparar'));
}

function smallChart(metric, periodId, { samples, series }) {
  const { color } = metrics[metric];
  if (periodId !== 'today') return miniRanges(series, color);
  return {
    heart_rate: () => daySparkline(samples, color, 40, 56), hrv: () => daySparkline(samples, color, 30, 56),
    spo2: () => oxygenBars(samples, 56), stress: () => stressBars(samples, 56),
  }[metric]();
}
