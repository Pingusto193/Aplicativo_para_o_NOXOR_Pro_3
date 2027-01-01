import { grouped } from './text.js';

/** Como cada assunto aparece no app inteiro: nome, símbolo e cor andam sempre juntos (MetricStyle.swift). */
export const subjects = {
  sleep: { title: 'Sono', symbol: 'moon', color: 'var(--sleep)' },
  activity: { title: 'Atividade', symbol: 'walk', color: 'var(--activity)' },
  band: { title: 'Pulseira', symbol: 'radio', color: 'var(--secondary)' },
  heart: { title: 'Frequência cardíaca', symbol: 'heart', color: 'var(--heart)' },
};

export const metrics = {
  heart_rate: { ...subjects.heart, unit: 'bpm', withUnit: (text) => `${text} bpm` },
  hrv: { title: 'HRV', symbol: 'pulse', color: 'var(--variability)', unit: 'ms', withUnit: (text) => `${text} ms` },
  spo2: { title: 'SpO₂', symbol: 'lungs', color: 'var(--oxygen)', unit: '%', withUnit: (text) => `${text}%` },
  // Não tem unidade. A escala, "de 100", só acompanha o número em destaque.
  stress: { title: 'Estresse', symbol: 'gauge', color: 'var(--stress)', unit: 'de 100', withUnit: (text) => text },
};

export const metricOrder = ['heart_rate', 'hrv', 'spo2', 'stress'];

export const periodOptions = (catalog, { withToday }) =>
  ['today', 'week', 'month', 'quarter', 'year']
    .filter((id) => withToday || id !== 'today').map((id) => ({ id, title: catalog.periods[id].title }));

export function rangeText(history) {
  return history.minimum === undefined ? '' : `Mín. ${grouped(history.minimum)} · Máx. ${grouped(history.maximum)}`;
}

/** "Subiu: era 73 bpm ontem". */
export function metricComparison(metric, period) {
  return ({ direction, previous }) => {
    const word = { stable: 'Estável', up: 'Subiu', down: 'Caiu' }[direction];
    return `${word}: era ${metrics[metric].withUnit(grouped(previous))} ${period.inPrevious}`;
  };
}

export const mean = (values) =>
  (values.length === 0 ? undefined : values.reduce((total, value) => total + value, 0) / values.length);
