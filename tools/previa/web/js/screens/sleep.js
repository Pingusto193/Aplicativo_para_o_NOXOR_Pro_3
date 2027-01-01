import { historyChart, scheduleChart } from '../charts/history.js';
import { hypnogram, stageColor, stageNames } from '../charts/hypnogram.js';
import { stageBar } from '../charts/mini.js';
import { el } from '../dom.js';
import { dragScroll } from '../drag.js';
import { icon } from '../icons.js';
import { periodOptions } from '../metrics.js';
import {
  button, caption, card, comparisonText, emptyMessage, fact, legendKey, readout, sectionTitle, segments, textButton,
  wideCard,
} from '../pieces.js';
import { queued, reveal } from '../reveal.js';
import { rolling } from '../rolling.js';
import { skeletonCards, skeletonStrip } from '../skeletons.js';
import { load, screen, valuesSheet } from '../stage.js';
import { store } from '../store.js';
import { clock, count, duration } from '../text.js';
import { difference } from './today.js';

/** Sono: a faixa de noites, a noite escolhida e a evolução. */
export function sleepScreen({ openTab }) {
  const node = screen({ title: 'Sono' });
  load(node.content, [skeletonStrip(), skeletonCards(230, 120)], () => content(store.data.sleep, openTab));
  return node;
}

function content(sleep, openTab) {
  if (sleep.strip.length === 0) {
    return emptyMessage(
      {
        symbol: 'moon-line', title: 'Nenhuma noite registrada',
        detail: 'Durma com a pulseira ajustada ao pulso. Pela manhã, sincronize para ver os estágios do sono aqui.',
      },
      button('Abrir pulseira', () => openTab('perfil'), { kind: 'secondary' }));
  }
  const last = sleep.strip.findLast((cell) => cell.minutes !== undefined);
  const night = el('div', { class: 'content-part' }, nightCards(sleep.nights[last.day]));
  return [
    nightStrip(sleep.strip, last.day, (day) => night.replaceChildren(...nightCards(sleep.nights[day]))),
    night, sectionTitle('Evolução'), ...evolution(sleep),
  ];
}

// ---- Faixa de noites ----

/** Uma barra por noite. Tocar escolhe a noite detalhada abaixo; o destaque desliza até ela. */
function nightStrip(cells, selected, choose) {
  const mark = el('span', { class: 'strip-mark', 'aria-hidden': 'true' });
  const buttons = cells.map((cell, index) => el(
    'button', {
      type: 'button', disabled: cell.minutes === undefined, 'aria-pressed': cell.day === selected,
      'aria-label': `${cell.name}, ${cell.minutes === undefined ? 'sem registro' : duration(cell.minutes)}`,
      onclick: () => pick(index),
    },
    el('span', { class: 'night' }, cell.minutes === undefined
      ? el('i', { class: 'empty' })
      // 10 horas ocupam a altura toda. As barras crescem da noite mais recente para trás.
      : el('i', { style: { '--height': `${Math.max(6, 46 * Math.min(1, cell.minutes / 600))}px`, '--order': Math.min(cells.length - 1 - index, 10) } })),
    el('span', { class: 'initial' }, cell.initial), el('span', { class: 'number' }, cell.number)));
  const track = el('div', { class: 'strip-track' }, mark, buttons);
  const node = reveal(el('div', { class: 'strip', id: 'faixa-noites' }, track));
  const pick = (index) => {
    mark.style.setProperty('--index', index);
    buttons.forEach((cell, place) => cell.setAttribute('aria-pressed', place === index));
    choose(cells[index].day);
  };
  mark.style.setProperty('--index', cells.findIndex((cell) => cell.day === selected));
  // Abre na noite mais recente, à direita.
  requestAnimationFrame(() => node.scrollTo({ left: node.scrollWidth, behavior: 'instant' }));
  return dragScroll(node, 'x');
}

// ---- Noite escolhida ----

function nightCards(detail) {
  const { night } = detail;
  const time = (symbol, minute, label) => el(
    'span', { class: 'with-icon', 'aria-label': `${label} às ${clock(minute)}` }, el('span', { class: 'bounces' }, icon(symbol)), rolling(clock(minute)));
  return [
    wideCard(
      el('div', { class: 'night-head' },
        el('p', { class: 'body-note' }, detail.title), rolling(duration(night.asleepMinutes), 'is-title'),
        el('div', { class: 'times' }, time('bed', night.start, 'Dormiu'), time('sunrise', night.end, 'Acordou')),
        detail.usualMinutes && caption(`${difference(night.asleepMinutes, detail.usualMinutes)} (${duration(detail.usualMinutes)})`)),
      hypnogram(night)),
    stageCard(night), vitals(detail),
  ];
}

const stageOrder = ['deep', 'rem', 'light', 'awake'];

/** Divisão da noite entre os estágios, com tempo e participação. */
function stageCard({ stages, asleepMinutes }) {
  return card(
    el('h3', { class: 'section' }, 'Estágios'), stageBar(stages),
    el('div', { class: 'stage-list' }, stageOrder.map((stage, index) => queued(el(
      'div', { class: 'stage-row' }, legendKey('dot', stageColor(stage)), el('span', { class: 'name' }, stageNames[stage]),
      // A participação é no tempo dormindo; acordado não entra.
      stage !== 'awake' && rolling(`${Math.round((stages[stage] / asleepMinutes) * 100)}%`, 'is-quiet'),
      rolling(duration(stages[stage]), 'is-strong')), index))),
    el('p', { class: 'caption is-faint' }, 'A pulseira estima os estágios por movimento e pulso. Não equivale a um exame do sono.'));
}

function vitals({ night, averageHeartRate, restingHeartRate, hrv, minimumOxygen }) {
  const item = (label, value, unit) => fact(label, value === undefined ? '–' : String(Math.round(value)), value === undefined ? '' : unit);
  return card(
    el('h3', { class: 'section' }, 'Durante o sono'),
    el('div', { class: 'facts is-pairs' },
      item('FC média', averageHeartRate, 'bpm'), item('FC de repouso', restingHeartRate, 'bpm'),
      item('HRV média', hrv, 'ms'), item('SpO₂ mínima', minimumOxygen, '%'),
      item('Eficiência', night.efficiency && night.efficiency * 100, '%'), item('Despertares', night.awakenings, '')),
    el('p', { class: 'caption is-faint' }, 'Eficiência é o tempo dormindo dividido pelo tempo na cama.'));
}

// ---- Evolução ----

function evolution(sleep) {
  const holder = el('div', { class: 'content-part' });
  const show = (id) => holder.replaceChildren(periodCard(sleep.periods[id], store.catalog.periods[id]));
  show('week');
  return [
    segments('Período', periodOptions(store.catalog, { withToday: false }), 'week', show), holder,
    regularityCard(sleep.regularity),
  ];
}

const nights = (value) => count(value, 'noite', 'noites');

function periodCard({ series, nights: total, averageMinutes, averageStages, comparison }, period) {
  if (total === 0) {
    return emptyMessage({
      symbol: 'calendar', title: 'Sem noites neste período', detail: 'Escolha um período maior ou sincronize a pulseira.',
    });
  }
  const summary = { label: 'Média por noite', value: duration(averageMinutes), detail: nights(total) };
  const reading = readout(summary);
  const detail = (bucket) => (bucket.isSingleDay ? undefined : `média de ${nights(bucket.days)}`);
  const goal = store.settings.sleepMinutes;
  return card(
    reading,
    historyChart({
      series, style: 'bars', color: 'var(--sleep)', label: 'Tempo dormindo por noite', format: duration, axis: 'hours',
      goal: { value: goal, label: `Meta de ${duration(goal)}` }, axisFormat: (minutes) => `${minutes / 60}h`,
      select: (bucket) => reading.update(bucket
        ? { label: bucket.label, value: duration(bucket.average), detail: detail(bucket) } : summary),
    }),
    comparisonText(comparison, ({ direction, current, previous }) => (direction === 'stable'
      ? `Igual ${period.toPrevious}`
      : `${duration(Math.abs(current - previous))} ${direction === 'up' ? 'a mais' : 'a menos'} por noite que ${period.inPrevious}`),
    `Ainda não há noites suficientes para comparar com ${period.previous}.`),
    el('div', { class: 'facts' }, ['deep', 'rem', 'light'].map((stage) => el(
      'div', { class: 'stage-average', 'aria-label': `Média de sono ${stageNames[stage]}` },
      el('span', { class: 'caption with-icon' }, legendKey('dot', stageColor(stage)), stageNames[stage]),
      rolling(averageStages[stage] === undefined ? '–' : duration(averageStages[stage]), 'is-strong')))),
    textButton('table', 'Ver valores', () => valuesSheet({
      title: 'Sono', subtitle: `Tempo dormindo · ${period.title}`,
      rows: series.buckets.toReversed().map((bucket) => ({ label: bucket.label, value: duration(bucket.average), detail: detail(bucket) })),
    })));
}

function regularityCard(regularity) {
  const { rating, deviation, nights: list, minimumNights } = regularity;
  const title = el('h3', { class: 'section' }, 'Regularidade');
  if (!rating) {
    return card(title, el('p', { class: 'body-note' }, `São necessárias ${minimumNights} noites nos últimos 14 dias. Até agora: ${list.length}.`));
  }
  return card(
    title, readout({ label: `Variação dos horários em ${list.length} noites`, value: `± ${duration(deviation)}`, detail: rating }),
    scheduleChart(regularity, regularity.first + regularity.initials.length - 1),
    el('p', { class: 'caption is-faint' }, 'Desvio-padrão dos horários de dormir e acordar em 14 dias. Até 30 min, muito regular; até 1h, regular. É uma convenção do app, não um critério médico.'));
}
