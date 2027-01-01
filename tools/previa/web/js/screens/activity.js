import { hourlySteps } from '../charts/day.js';
import { historyChart } from '../charts/history.js';
import { goalRing } from '../charts/mini.js';
import { el } from '../dom.js';
import { confetti, ripple } from '../effects.js';
import { icon } from '../icons.js';
import { periodOptions } from '../metrics.js';
import {
  caption, card, comparisonText, divided, emptyMessage, fact, facts, readout, sectionTitle, segments, textButton, wideCard,
} from '../pieces.js';
import { afterReveal } from '../reveal.js';
import { rolling } from '../rolling.js';
import { skeletonCards } from '../skeletons.js';
import { load, screen, valuesSheet } from '../stage.js';
import { store } from '../store.js';
import { compact, count, distance, distanceSymbol, grouped } from '../text.js';
import { goalSheet } from './goals.js';

/** Atividade: a meta de hoje, as horas do dia e a evolução. */
export function activityScreen({ refresh }) {
  const node = screen({
    title: 'Atividade',
    trailing: el('button', { type: 'button', class: 'round press', id: 'editar-meta', 'aria-label': 'Meta', onclick: () => goalSheet(refresh) }, icon('target')),
  });
  load(node.content, [skeletonCards(150, 150)], () => {
    const { today, activity, nowMinute } = store.data;
    return [goalCard(today.activity, () => node), hourlyCard(today.hourlySteps, nowMinute, activity), sectionTitle('Evolução'), ...evolution(activity)];
  });
  return node;
}

// ---- Hoje ----

function goalCard(activity, screenNode) {
  const steps = activity?.steps ?? 0;
  const goal = store.settings.steps;
  const share = steps / goal;
  const wave = ripple('var(--activity)');
  const ring = el(
    'div', { class: 'goal' }, wave, goalRing(share, 'var(--activity)', 112, 12),
    el('div', { class: 'goal-center' }, el('span', { class: 'bounces' }, icon(share >= 1 ? 'check' : 'walk')),
      rolling(`${Math.floor(share * 100)}%`, 'is-strong')));
  if (share >= 1) afterReveal(ring, () => celebrate(wave, screenNode()));
  const { unit } = store.settings;
  return wideCard(
    el('div', { class: 'goal-row' }, ring, el(
      'div', { class: 'stack-tiny' }, el('span', { class: 'card-label' }, 'Passos hoje'), rolling(grouped(steps), 'is-steps'),
      caption(steps >= goal
        ? `Meta de ${grouped(goal)} cumprida` : `Faltam ${grouped(goal - steps)} para a meta de ${grouped(goal)}`))),
    divided(),
    facts(
      fact('Distância', activity ? distance(activity.distanceMeters, unit) : '–', activity ? distanceSymbol(unit) : ''),
      fact('Calorias ativas', activity ? grouped(activity.energy) : '–', activity ? 'kcal' : ''),
      fact('Em movimento', activity ? String(activity.activeHours) : '–', activity ? 'h' : '')),
    !activity && caption('Nenhum passo registrado hoje. Sincronize a pulseira para atualizar.'));
}

/** Festeja uma vez, não a cada visita à aba. */
function celebrate(wave, node) {
  if (store.hasCelebrated || !node.isConnected || node.closest('[hidden]')) return;
  store.hasCelebrated = true;
  wave.go();
  confetti(node);
}

function hourlyCard(hourly, nowMinute, { stepsForActiveHour }) {
  const peak = Math.max(...hourly);
  const hour = hourly.indexOf(peak);
  const summary = peak === 0
    ? { label: 'Hora mais ativa', value: '–' }
    : { label: 'Hora mais ativa', value: `${hour}h às ${hour + 1}h`, detail: `${grouped(peak)} passos` };
  const reading = readout(summary);
  // Zero e "a pulseira ainda não enviou" são indistinguíveis aqui.
  const describe = (selected) => ({
    label: `Entre ${selected}h e ${selected + 1}h`, value: hourly[selected] === 0 ? '–' : grouped(hourly[selected]),
    unit: hourly[selected] === 0 ? '' : hourly[selected] === 1 ? 'passo' : 'passos',
    detail: hourly[selected] === 0 ? 'nenhum passo registrado' : undefined,
  });
  return card(
    reading,
    hourlySteps({ hourly, lastHour: Math.floor(nowMinute / 60), select: (selected) => reading.update(selected === null ? summary : describe(selected)) }),
    el('p', { class: 'caption is-faint' }, `Hora em movimento: ao menos ${stepsForActiveHour} passos.`),
    textButton('table', 'Ver valores', () => valuesSheet({
      title: 'Passos por hora', subtitle: 'Hoje',
      rows: hourly.map((steps, index) => ({ label: `${index}h às ${index + 1}h`, value: `${grouped(steps)} passos`, steps })).filter((row) => row.steps > 0),
    })));
}

// ---- Evolução ----

function evolution({ periods }) {
  const holder = el('div', { class: 'content-part' });
  const show = (id) => holder.replaceChildren(periodCard(periods[id], store.catalog.periods[id]));
  show('week');
  return [segments('Período', periodOptions(store.catalog, { withToday: false }), 'week', show), holder];
}

function periodCard(history, period) {
  const { series, averageSteps, averageDistance, averageEnergy, totalSteps, comparison, dailySteps } = history;
  if (dailySteps.length === 0) {
    return emptyMessage({
      symbol: 'calendar', title: 'Sem passos neste período', detail: 'Escolha um período maior ou sincronize a pulseira.',
    });
  }
  const { steps: goal, unit } = store.settings;
  const days = (bucket) => count(bucket.days, 'dia', 'dias');
  const text = (value) => (value === undefined ? '–' : grouped(value));
  const summary = { label: 'Média por dia', value: text(averageSteps), unit: 'passos', detail: `Total ${grouped(totalSteps)}` };
  const reading = readout(summary);
  return card(
    reading,
    historyChart({
      series, style: 'bars', color: 'var(--activity)', label: 'Passos por dia', format: grouped, axisFormat: compact,
      goal: { value: goal, label: `Meta de ${grouped(goal)} passos` },
      select: (bucket) => reading.update(bucket ? {
        label: bucket.label, value: grouped(bucket.average), unit: 'passos',
        detail: bucket.isSingleDay ? undefined : `por dia, em ${days(bucket)}`,
      } : summary),
    }),
    comparisonText(comparison, ({ direction, current, previous }) => (direction === 'stable'
      ? `Estável em relação ${period.toPrevious}`
      : `${grouped(Math.abs(current - previous))} passos ${direction === 'up' ? 'a mais' : 'a menos'} por dia que ${period.inPrevious}`),
    `Ainda não há dias suficientes para comparar com ${period.previous}.`),
    divided(),
    facts(
      fact('Dias na meta', `${dailySteps.filter((steps) => steps >= goal).length} de ${dailySteps.length}`),
      fact('Distância por dia', averageDistance === undefined ? '–' : distance(averageDistance, unit), distanceSymbol(unit)),
      fact('Calorias por dia', text(averageEnergy), 'kcal')),
    el('p', { class: 'caption is-faint' }, 'As médias não contam o dia de hoje, que ainda está em andamento.'),
    textButton('table', 'Ver valores', () => valuesSheet({
      title: 'Passos', subtitle: period.title,
      rows: series.buckets.toReversed().map((bucket) => ({
        label: bucket.label, value: `${grouped(bucket.average)} passos`, detail: bucket.isSingleDay ? undefined : `média por dia, ${days(bucket)}`,
      })),
    })));
}
