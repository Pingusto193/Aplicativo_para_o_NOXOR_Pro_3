import { el, set, svg } from '../dom.js';
import { animate, motion } from '../motion.js';
import { draws } from '../reveal.js';
import { rolling } from '../rolling.js';
import { clock, count } from '../text.js';
import { dialHand, dialSweep } from './dial-pieces.js';
import { arcPath, dialGeometry, line, minuteAt, polar } from './geometry.js';
import { stageNames } from './hypnogram.js';
import { touchable } from './touch.js';

const side = 360;
const dial = dialGeometry(side);

/**
 * Mostrador de 24 horas, a assinatura visual do app: meia-noite no alto, meio-dia embaixo. De fora para dentro:
 * sono, passos por hora e frequência cardíaca. Ao entrar na tela, o ponteiro percorre o dia desde o começo da
 * noite e desenha cada coisa quando passa por ela.
 */
export function dayDial(today, nowMinute) {
  // Na primeira hora de sono, que costuma cair antes da meia-noite. A folga cobre a ponta redonda do arco.
  const firstMinute = Math.min(0, (today.dial.sleepArcs[0]?.[0] ?? 0) - 12);
  const sweep = dialSweep(dial);
  const hand = dialHand(dial);
  const pointer = dialPointer();
  const center = centerReading(today, nowMinute);
  const node = el(
    'div', {
      class: 'dial-holder', role: 'slider', tabindex: 0, 'aria-label': 'Mostrador das 24 horas do dia',
      'aria-valuemin': 0, 'aria-valuemax': 1439, id: 'mostrador',
    },
    svg(
      'svg', { class: 'dial', viewBox: `0 0 ${side} ${side}`, 'aria-hidden': 'true' }, sweep.mask, face(nowMinute),
      svg('g', { mask: sweep.reference }, marks(today)), hand.node, pointer.node),
    center.node);

  let selected = null;
  const select = (minute) => {
    if (minute === selected) return;
    selected = minute;
    pointer.moveTo(minute);
    const text = center.show(minute);
    node.setAttribute('aria-valuenow', minute ?? nowMinute);
    node.setAttribute('aria-valuetext', text);
  };
  select(undefined);
  select(null);
  touchable(node, (place) => select(place && minuteAt(place.x, place.y)));
  node.addEventListener('keydown', (event) => {
    const direction = { ArrowRight: 60, ArrowUp: 60, ArrowLeft: -60, ArrowDown: -60 }[event.key];
    if (!direction) return;
    event.preventDefault();
    select(Math.min(1439, Math.max(0, (selected ?? nowMinute) + direction)));
  });

  let stop = () => {};
  const paint = (progress) => {
    const minute = firstMinute + (nowMinute - firstMinute) * progress;
    // A barra da hora atual fica adiante do ponteiro: o recorte termina depois dela.
    sweep.open(firstMinute, minute + 60 * progress);
    hand.turnTo(minute);
  };
  paint(0);
  return draws(node, {
    play() {
      stop();
      hand.ripple();
      stop = animate(motion.sweep, paint);
    },
    reset() {
      stop();
      hand.rest();
      paint(0);
    },
  });
}

/** Trilhos e marcas de hora. Não depende dos dados. */
function face(nowMinute) {
  const track = { class: 'track', fill: 'none', 'stroke-width': dial.sleepWidth };
  return svg(
    'g', {}, svg('path', { ...track, d: arcPath(dial, 0, nowMinute, dial.sleepRadius) }),
    svg('path', { ...track, opacity: 0.4, d: arcPath(dial, nowMinute, 1439.9, dial.sleepRadius) }),
    Array.from({ length: 24 }, (_, hour) => {
      const minute = hour * 60;
      const [x, y] = polar(dial, minute, dial.labelRadius);
      const [cx, cy] = polar(dial, minute + 30, dial.stepsBase);
      const [x1, y1] = polar(dial, minute, dial.labelRadius - 3);
      const [x2, y2] = polar(dial, minute, dial.labelRadius + 3);
      return [
        hour % 6 === 0
          ? svg('text', { class: 'hour', x, y: y + 4, 'text-anchor': 'middle' }, `${hour}h`)
          : svg('line', { class: 'hour-tick', x1, y1, x2, y2 }),
        svg('circle', { class: 'hour-base', cx, cy, r: 1.2, opacity: minute < nowMinute ? 0.6 : 0.25 }),
      ];
    }));
}

/** Sono, passos e batimentos. */
function marks({ dial: timeline, hourlySteps }) {
  const { sleepArcs, heartOutline, heartRange, peakSteps } = timeline;
  const arcs = sleepArcs.map(([start, end]) => svg('path', {
    d: arcPath(dial, start, end, dial.sleepRadius), fill: 'none', stroke: 'var(--sleep)', 'stroke-width': dial.sleepWidth,
  }));
  // Só as pontas da noite são redondas; as interrupções ficam retas.
  const ends = sleepArcs.length > 0 ? [sleepArcs[0][0], sleepArcs.at(-1)[1]] : [];
  const caps = ends.map((minute) => {
    const [cx, cy] = polar(dial, minute, dial.sleepRadius);
    return svg('circle', { cx, cy, r: dial.sleepWidth / 2, fill: 'var(--sleep)' });
  });
  const steps = hourlySteps.flatMap((value, hour) => {
    if (value === 0) return [];
    const length = Math.max(4, ((dial.stepsTop - dial.stepsBase) * value) / peakSteps);
    const points = [dial.stepsBase, dial.stepsBase + length].map((radius) => polar(dial, hour * 60 + 30, radius));
    return [svg('path', { d: line(points), stroke: 'var(--activity)', 'stroke-width': 6, 'stroke-linecap': 'round' })];
  });
  const beat = ([minute, value]) => {
    const share = (value - heartRange[0]) / (heartRange[1] - heartRange[0]);
    return polar(dial, minute, dial.heartInner + (dial.heartOuter - dial.heartInner) * share);
  };
  const heart = heartOutline.map((part) => {
    const points = part.map(beat);
    return points.length === 1
      ? svg('circle', { cx: points[0][0], cy: points[0][1], r: 1.5, fill: 'var(--heart)' })
      : svg('path', { class: 'trace', d: line(points), stroke: 'var(--heart)' });
  });
  return [...arcs, ...caps, ...steps, ...heart];
}

/** Raio que acompanha o dedo. */
function dialPointer() {
  const ray = svg('line', {});
  const end = svg('circle', { r: 4 });
  const node = svg('g', { class: 'pointer' }, ray, end);
  return {
    node,
    moveTo(minute) {
      node.classList.toggle('is-shown', minute !== null && minute !== undefined);
      if (minute === null || minute === undefined) return;
      const [x1, y1] = polar(dial, minute, dial.heartInner - 2);
      const [x2, y2] = polar(dial, minute, dial.sleepRadius + 8);
      set(ray, { x1, y1, x2, y2 });
      set(end, { cx: x2, cy: y2 });
    },
  };
}

function centerReading(today, nowMinute) {
  const title = el('span', { class: 'caption' });
  const number = rolling('–');
  const unit = el('span', { class: 'unit' }, 'bpm');
  const note = el('span', { class: 'caption' });
  const latest = today.heartRate.at(-1);
  const write = (heading, heartRate, detail) => {
    title.textContent = heading;
    number.setText(heartRate === null ? '–' : String(heartRate));
    unit.hidden = heartRate === null;
    note.textContent = detail;
    return `${heading}, ${heartRate === null ? 'sem batimentos registrados' : `${heartRate} batimentos por minuto`}, ${detail}`;
  };
  return {
    node: el('div', { class: 'dial-center', 'aria-hidden': 'true' }, title, el('span', { class: 'line' }, number, unit), note),
    show(minute) {
      if (minute === null || minute === undefined) {
        return latest
          ? write('Última FC', Math.round(latest[1]), `às ${clock(latest[0])}`)
          : write('Frequência cardíaca', null, 'sem registro hoje');
      }
      const reading = readingAt(today, minute);
      return write(clock(minute), reading.heartRate, describe(reading, nowMinute));
    },
  };
}

/** O que havia em um instante, com as mesmas regras de DayTimeline.swift. */
function readingAt(today, minute) {
  const near = today.heartRate.reduce(
    (best, sample) => (!best || Math.abs(sample[0] - minute) < Math.abs(best[0] - minute) ? sample : best), null);
  return {
    minute,
    heartRate: near && Math.abs(near[0] - minute) <= 22 ? Math.round(near[1]) : null,
    steps: today.hourlySteps[Math.floor(minute / 60)] ?? 0,
    stage: stageAt(today.night, minute),
  };
}

function stageAt(night, minute) {
  if (!night) return null;
  // A noite pode ter começado ontem: o trecho das 23h pertence ao arco antes da meia-noite.
  const position = minute < night.end ? minute : minute - 1440;
  return night.segments.find(([, start, minutes]) => position >= start && position < start + minutes)?.[0] ?? null;
}

function describe({ minute, heartRate, steps, stage }, nowMinute) {
  if (minute > nowMinute) return 'ainda não chegou';
  if (stage) return stage === 'awake' ? 'Acordado à noite' : `Sono ${stageNames[stage]}`;
  const hour = Math.floor(minute / 60);
  // Sem batimentos nem passos, não dá para saber se a pessoa ficou parada ou estava sem a pulseira.
  const text = steps === 0 && heartRate === null ? 'sem registro' : count(steps, 'passo', 'passos');
  return `${text}\nentre ${hour}h e ${hour + 1}h`;
}
