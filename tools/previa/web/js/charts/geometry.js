/** Converte minutos do dia em ângulos e define o raio de cada anel, como DialGeometry no app. */
export function dialGeometry(side) {
  const radius = side / 2;
  return {
    side,
    radius,
    labelRadius: radius - 9,
    sleepRadius: radius - 28,
    sleepWidth: 11,
    stepsBase: radius * 0.585,
    stepsTop: radius - 40,
    heartOuter: radius * 0.55,
    heartInner: radius * 0.4,
    centerRadius: radius * 0.38,
  };
}

/** Meia-noite no alto, no sentido do relógio. */
export function polar(dial, minute, radius) {
  const angle = (minute / 1440) * 2 * Math.PI - Math.PI / 2;
  return [dial.radius + radius * Math.cos(angle), dial.radius + radius * Math.sin(angle)];
}

export function arcPath(dial, from, to, radius) {
  const [x1, y1] = polar(dial, from, radius);
  const [x2, y2] = polar(dial, to, radius);
  return `M${x1} ${y1}A${radius} ${radius} 0 ${to - from > 720 ? 1 : 0} 1 ${x2} ${y2}`;
}

/** Horário sob o dedo, arredondado a 5 minutos. `x` e `y` em frações do lado. */
export function minuteAt(x, y) {
  const turn = Math.atan2(y - 0.5, x - 0.5) / (2 * Math.PI) + 0.25;
  return Math.min(1435, Math.floor((turn < 0 ? turn + 1 : turn) * 288) * 5);
}

export const line = (points) => points.map(([x, y], index) => `${index ? 'L' : 'M'}${x} ${y}`).join('');

/** Divide uma sequência ordenada onde a distância entre vizinhos passa de `gap`. */
export function split(items, gap, position) {
  const parts = [];
  for (const item of items) {
    const last = parts.at(-1)?.at(-1);
    if (last && position(item) - position(last) <= gap) parts.at(-1).push(item);
    else parts.push([item]);
  }
  return parts;
}
