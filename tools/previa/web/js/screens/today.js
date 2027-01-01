import { dayDial } from '../charts/dial.js';
import { baselineGauge, daySparkline, goalRing, levelBar, oxygenBars, stageBar, stressBars, weekSparkline } from '../charts/mini.js';
import { el } from '../dom.js';
import { progressRing } from '../effects.js';
import { battery, icon } from '../icons.js';
import { mean, metrics, subjects } from '../metrics.js';
import {
  button, caption, card, cardButton, cardHeader, closeCard, divided, emptyMessage, figure, legendKey, sectionTitle,
  textButton,
} from '../pieces.js';
import { queued, reveal } from '../reveal.js';
import { rolling } from '../rolling.js';
import { skeletonCards, skeletonDial } from '../skeletons.js';
import { load, push, screen, sheet } from '../stage.js';
import { onBand, presentation, store } from '../store.js';
import { clock, duration, grouped } from '../text.js';
import { bandScreen } from './band.js';
import { metricScreen } from './metric.js';

/** Hoje: o mostrador, a recuperação, os cartões do dia e os destaques. */
export function todayScreen({ openTab, connect }) {
  const body = el('div', { class: 'content-part' });
  const node = screen({ title: 'Hoje', hasBar: false }, header(() => node, connect), body);
  load(body, [skeletonDial(), skeletonCards(120)], () => (store.data.today.isEmpty
    ? noDataYet(connect) : content(store.data, () => node, openTab)));
  return node;
}

function header(screenNode, connect) {
  const { dateTitle, greeting } = store.data;
  const name = store.settings.name.trim();
  const pill = bandPill(() => push(screenNode(), bandScreen(connect), pill));
  return reveal(el(
    'header', { class: 'today-header' },
    el('p', { class: 'note is-large' }, dateTitle), el('h1', { class: 'greeting' }, name ? `${greeting}, ${name}` : greeting),
    queued(pill, 1)));
}

/** Situação da pulseira. Tocar abre a tela dela. */
function bandPill(open) {
  const mark = el('span', { class: 'mark' });
  const text = el('span', {});
  const level = rolling('');
  const charge = el('span', { class: 'battery' }, el('i', { class: 'divider' }), el('span', { class: 'battery-symbol' }), level);
  const node = el('button', { type: 'button', class: 'pill press', onclick: open }, mark, text, charge);
  const ring = progressRing();
  let shown = null;
  return onBand(node, (band) => {
    const now = presentation(band);
    const key = now.progress === undefined ? now.symbol : 'ring';
    if (key !== shown) {
      mark.replaceChildren(key === 'ring' ? ring : el(
        'span', { class: now.isWorking ? 'works' : 'pops', style: { color: `var(--${now.tone})` } }, icon(now.symbol)));
      shown = key;
    }
    if (key === 'ring') ring.setLevel(now.progress);
    text.textContent = now.summary;
    charge.hidden = band.battery === undefined;
    if (band.battery !== undefined) {
      charge.querySelector('.battery-symbol').replaceChildren(battery(band.battery));
      level.setText(`${band.battery}%`);
    }
    node.setAttribute('aria-label', `Pulseira. ${now.summary}${band.battery === undefined ? '' : `, bateria em ${band.battery}%`}`);
  });
}

/** Primeira tela de quem ainda não sincronizou nada. */
function noDataYet(connect) {
  return emptyMessage(
    {
      symbol: 'band', title: 'Nenhuma medição ainda',
      detail: 'Conecte a pulseira para trazer o sono, os batimentos e os passos que ela já guardou.',
    },
    button('Conectar pulseira', connect, { id: 'conectar-pulseira' }));
}

function content({ today, nowMinute }, screenNode, openTab) {
  return [
    dialSection(today, nowMinute),
    sectionTitle('Recuperação'), recoveryCard(today.recovery),
    sectionTitle('Seu dia'), sleepCard(today, () => openTab('sono')),
    el('div', { class: 'grid' }, heartCard(today, screenNode), variabilityCard(today, screenNode),
      activityCard(today, () => openTab('atividade')), stressCard(today, screenNode)),
    oxygenCard(today, screenNode),
    today.insights.length > 0 && [sectionTitle('Destaques'), insights(today.insights)],
  ];
}

// ---- Mostrador ----

function dialSection(today, nowMinute) {
  const average = mean(today.heartRate.map((sample) => sample[1]));
  const item = (label, shape, color, value) => el(
    'div', { class: 'legend-item' }, el('span', { class: 'caption' }, legendKey(shape, color), label), rolling(value ?? '–', 'is-strong'));
  return reveal(el(
    'div', { class: 'dial-section' }, el('div', { class: 'sinks' },
      dayDial(today, nowMinute),
      el('div', { class: 'dial-legend' },
        item('Sono', 'arc', 'var(--sleep)', today.night && duration(today.night.asleepMinutes)),
        item('Passos', 'bar', 'var(--activity)', today.activity && grouped(today.activity.steps)),
        item('FC média', 'line', 'var(--heart)', average && `${Math.round(average)} bpm`)))));
}

// ---- Recuperação ----

const signalStyles = {
  heartRateVariability: { color: 'var(--variability)', text: (value) => `${Math.round(value)} ms` },
  restingHeartRate: { color: 'var(--heart)', text: (value) => `${Math.round(value)} bpm` },
  sleepDuration: { color: 'var(--sleep)', text: duration },
};
const positions = { below: 'down', typical: 'equal', above: 'up' };

/** Sem nota inventada: cada sinal ao lado do que é habitual para a própria pessoa. */
function recoveryCard(recovery) {
  const parts = {
    learning: () => {
      const { collected = 0, required } = recovery;
      return [el(
        'div', { class: 'stack-small' }, el('b', { class: 'strong' }, 'Aprendendo o seu habitual'),
        el('p', { class: 'body-note' }, `Com ${required} noites registradas, o app passa a comparar HRV, FC de repouso e sono com o seu próprio histórico.`),
        levelBar(collected / Math.max(1, required)), caption(`${collected} de ${required} noites`))];
    },
    missingLastNight: () => [el(
      'div', { class: 'stack-small' }, el('b', { class: 'strong' }, 'Sem dados da última noite'),
      el('p', { class: 'body-note' }, 'A comparação volta a aparecer quando a pulseira registrar uma noite de sono.'))],
    standings: () => recovery.signals.map((signal, index) => queued(signalRow(signal), index)),
  }[recovery.state]();
  return card(...parts, divided(), textButton('info', 'Como isto é calculado', () => explanation(recovery)));
}

function signalRow(signal) {
  const { color, text } = signalStyles[signal.signal];
  const label = signal.positionLabel[0].toUpperCase() + signal.positionLabel.slice(1);
  return el(
    'div', { class: 'signal' },
    el('div', { class: 'between' }, el('span', { class: 'body-note' }, signal.title), rolling(text(signal.value), 'is-strong')),
    baselineGauge(signal, color),
    el('div', { class: 'between caption' }, el('span', { class: 'with-icon' }, icon(positions[signal.position]), label),
      el('span', {}, `Habitual ${text(signal.low)} a ${text(signal.high)}`)));
}

function explanation({ summary, version }) {
  const paragraph = (title, text) => reveal(el(
    'div', { class: 'paragraph' }, el('h3', {}, title), el('p', { class: 'body-note' }, text)));
  sheet({ title: 'Recuperação', size: 'medium', closing: 'Fechar' }, () => [
    paragraph('O que mostra', summary),
    paragraph('Faixa habitual', 'É a sua mediana mais ou menos a variação normal dos seus dias. Metade da barra colorida fica de cada lado do seu centro.'),
    paragraph('Por que não há uma nota', 'Resumir a recuperação em um percentual exigiria uma fórmula validada, e a pulseira não oferece uma. O app mostra os sinais separados para você tirar as suas conclusões.'),
    paragraph('O que não é', 'Não é avaliação médica. Estimativas de pulseiras variam com o ajuste no pulso, a temperatura e o movimento.'),
    caption(`Modelo ${version}`),
  ]);
}

// ---- Cartões ----

const noReading = () => el('p', { class: 'body-note is-faint' }, 'Sem registro hoje');

function sleepCard({ night, previousNight, usualSleepMinutes }, open) {
  const header = cardHeader({ ...subjects.sleep, title: night ? 'Sono desta noite' : 'Sono' }, true);
  const content = night
    ? closeCard(
      header,
      el('div', { class: 'between' }, figure(duration(night.asleepMinutes)), el('span', { class: 'note' }, `${clock(night.start)} às ${clock(night.end)}`)),
      stageBar(night.stages),
      usualSleepMinutes && caption(difference(night.asleepMinutes, usualSleepMinutes)))
    : closeCard(header, el('p', { class: 'body-note' }, previousNight
      ? `A noite de hoje ainda não chegou. Última registrada: ${previousNight.when}, ${duration(previousNight.asleepMinutes)}.`
      : 'Nenhuma noite registrada nesta semana.'));
  return cardButton(content, 'Sono. Abre a aba Sono', open);
}

export function difference(minutes, usual) {
  const change = minutes - usual;
  if (Math.abs(change) < 10) return 'Igual à sua noite típica';
  return `${duration(Math.abs(change))} ${change > 0 ? 'acima' : 'abaixo'} da sua noite típica`;
}

function miniCard(header, value, unit, note, chart) {
  const node = card(
    cardHeader(header), value === undefined ? noReading() : [figure(value, unit), el('p', { class: 'caption' }, note ?? ' ')],
    el('div', { class: 'spring' }), chart && el('div', { class: 'mini-chart' }, chart));
  node.classList.add('is-mini');
  return node;
}

function metricCard(metric, screenNode, content, label) {
  const node = cardButton(content, label, () => push(screenNode(), (options) => metricScreen(metric, 'today', options), node));
  return node;
}

function heartCard({ heartRate, restingHeartRate }, screenNode) {
  const latest = heartRate.at(-1);
  const note = restingHeartRate !== undefined
    ? `Repouso ${Math.round(restingHeartRate)} bpm` : latest && `Às ${clock(latest[0])}`;
  return metricCard('heart_rate', screenNode, miniCard(
    { ...metrics.heart_rate, title: 'Coração' }, latest && grouped(latest[1]), 'bpm', note,
    latest && daySparkline(heartRate, 'var(--heart)', 40)), 'Frequência cardíaca');
}

function variabilityCard({ hrvWeek }, screenNode) {
  const today = hrvWeek.find((point) => point.slot === 6);
  return metricCard('hrv', screenNode, miniCard(
    metrics.hrv, today && grouped(today.average), 'ms', 'Média de hoje · 7 dias',
    hrvWeek.length > 0 && weekSparkline(hrvWeek, 'var(--variability)', 20)), 'HRV');
}

function stressCard({ stress }, screenNode) {
  const average = mean(stress.map((sample) => sample[1]));
  return metricCard('stress', screenNode, miniCard(
    metrics.stress, average === undefined ? undefined : grouped(average), 'de 100', 'Média de hoje',
    stress.length > 0 && stressBars(stress)), 'Estresse');
}

function activityCard({ activity }, open) {
  const goal = store.settings.steps;
  const share = (activity?.steps ?? 0) / goal;
  return cardButton(miniCard(
    subjects.activity, activity && grouped(activity.steps), 'passos', `Meta ${grouped(goal)}`,
    el('div', { class: 'ring-and-text' }, goalRing(share, 'var(--activity)', 38, 6),
      el('span', { class: 'caption' }, share >= 1 ? 'Meta cumprida' : `${Math.floor(share * 100)}% da meta`))),
  'Atividade. Abre a aba Atividade', open);
}

function oxygenCard({ oxygen }, screenNode) {
  const low = Math.min(...oxygen.map((sample) => sample[3] ?? sample[1]));
  const high = Math.max(...oxygen.map((sample) => sample[4] ?? sample[1]));
  const content = card(el(
    'div', { class: 'beside' },
    el('div', { class: 'stack-small' }, cardHeader(metrics.spo2), oxygen.length > 0
      ? [figure(`${Math.trunc(low)} a ${Math.trunc(high)}`, '%'), el('p', { class: 'caption' }, 'Mínima e máxima de hoje')] : noReading()),
    oxygen.length > 0 && el('div', { class: 'side-chart' }, oxygenBars(oxygen))));
  return metricCard('spo2', screenNode, content, 'SpO₂');
}

// ---- Destaques ----

/** Observações calculadas no aparelho. O método de cada uma fica à vista. */
function insights(list) {
  return card(...list.flatMap((insight, index) => [
    index > 0 && divided(),
    queued(el(
      'div', { class: 'insight' },
      el('span', { class: 'bounces', style: { color: subjects[insight.topic].color } }, icon(subjects[insight.topic].symbol)),
      el('div', {}, el('b', { class: 'strong' }, insight.title), el('p', { class: 'body-note' }, insight.detail),
        el('p', { class: 'caption is-faint' }, insight.method))), index),
  ]));
}
