import { set, svg } from '../dom.js';

/** Peças do mostrador em movimento, usadas na tela Hoje e na marca do app. */

let sweeps = 0;

/** Recorte que revela o mostrador no sentido do relógio, entre dois horários. */
export function dialSweep({ radius, side }) {
  const id = `varredura-${sweeps += 1}`;
  const turn = Math.PI * radius;
  const ring = svg('circle', {
    cx: radius, cy: radius, r: radius / 2, fill: 'none', stroke: 'white', 'stroke-width': radius,
  });
  return {
    reference: `url(#${id})`,
    mask: svg('mask', { id, maskUnits: 'userSpaceOnUse', x: 0, y: 0, width: side, height: side }, ring),
    open(from, to) {
      const share = Math.min(1, Math.max(0, (to - from) / 1440));
      set(ring, {
        'stroke-dasharray': `${share * turn} ${turn}`, transform: `rotate(${(from / 1440) * 360 - 90} ${radius} ${radius})`,
      });
    },
  };
}

/** Ponteiro do horário atual. Ao chegar, duas ondas saem da ponta dele e param. */
export function dialHand({ radius, sleepRadius }) {
  const top = radius - sleepRadius;
  const waves = svg('circle', { class: 'hand-wave', cx: radius, cy: top, r: 9 });
  const node = svg('g', { class: 'hand' }, waves, svg('rect', { x: radius - 1, y: top - 10, width: 2, height: 20, rx: 1 }));
  return {
    node,
    turnTo: (minute) => node.setAttribute('transform', `rotate(${(minute / 1440) * 360} ${radius} ${radius})`),
    ripple: () => waves.classList.add('is-out'),
    rest: () => waves.classList.remove('is-out'),
  };
}
