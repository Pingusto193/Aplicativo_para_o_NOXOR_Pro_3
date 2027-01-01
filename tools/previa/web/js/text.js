/** Textos no formato do app (Packages/BandKit, DisplayText.swift). */

/** 12345 → "12.345". */
export function grouped(value) {
  const digits = String(Math.abs(Math.round(value))).replace(/\B(?=(\d{3})+$)/g, '.');
  return value < 0 && Math.round(value) !== 0 ? `−${digits}` : digits;
}

/** 4.86 → "4,9". */
function decimal(value) {
  const scaled = Math.round(Math.abs(value) * 10);
  const sign = value < 0 && scaled > 0 ? '−' : '';
  return `${sign}${grouped(Math.floor(scaled / 10))},${scaled % 10}`;
}

/** Curto, para eixos: "0", "500", "2,5 mil", "15 mil". */
export function compact(value) {
  if (Math.abs(value) < 1000) return grouped(value);
  return `${decimal(value / 1000).replace(/,0$/, '')} mil`;
}

/** "1 noite", "12 noites". */
export function count(value, singular, plural) {
  return `${grouped(value)} ${value === 1 ? singular : plural}`;
}

/** Minutos por extenso curto: "7h 18min", "8h", "45min". */
export function duration(minutes) {
  const total = Math.round(minutes);
  const hours = Math.floor(total / 60);
  const rest = total % 60;
  if (hours === 0) return `${rest}min`;
  return rest === 0 ? `${hours}h` : `${hours}h ${rest}min`;
}

/** Minutos do dia em relógio de 24 horas. Aceita valores negativos: −48 → "23:12". */
export function clock(minute) {
  const wrapped = ((Math.round(minute) % 1440) + 1440) % 1440;
  return `${String(Math.floor(wrapped / 60)).padStart(2, '0')}:${String(wrapped % 60).padStart(2, '0')}`;
}

const units = { kilometers: { length: 1000, symbol: 'km' }, miles: { length: 1609.344, symbol: 'mi' } };

export const distance = (meters, unit) => decimal(meters / units[unit].length);
export const distanceSymbol = (unit) => units[unit].symbol;
