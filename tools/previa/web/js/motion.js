/**
 * O ritmo do app, com os mesmos números de App/DesignSystem/Motion/Motion.swift.
 *
 * Movimento sem fim só existe enquanto algo está mesmo acontecendo: carregar, buscar, sincronizar ou medir.
 */

const root = document.documentElement;
const system = matchMedia('(prefers-reduced-motion: reduce)');

/** O computador ou o iPhone pede menos movimento. */
export const systemIsStill = () => system.matches;

/** A prévia segue o aparelho, até a pessoa escolher outra coisa no painel. */
export const isStill = () => root.dataset.motion === 'reduced';

export function setStill(still) {
  root.dataset.motion = still ? 'reduced' : 'full';
}

/** A mola do SwiftUI: `duration` é o tempo que ela parece durar e `bounce`, o quanto passa do ponto. */
function spring(duration, bounce) {
  const damping = 1 - bounce;
  const speed = (2 * Math.PI) / duration;
  const swing = speed * Math.sqrt(1 - damping ** 2);
  const settled = Math.log(1000) / (damping * speed);
  return {
    duration: settled * 1000,
    value(progress) {
      const time = progress * settled;
      const fade = Math.exp(-damping * speed * time);
      return 1 - fade * (Math.cos(swing * time) + ((damping * speed) / swing) * Math.sin(swing * time));
    },
  };
}

/** A curva com dois pontos de controle, igual à do CSS e à do SwiftUI. */
function curve(x1, y1, x2, y2, seconds) {
  const bezier = (a, b, t) => 3 * a * t * (1 - t) ** 2 + 3 * b * t ** 2 * (1 - t) + t ** 3;
  return {
    duration: seconds * 1000,
    value(progress) {
      let low = 0;
      let high = 1;
      for (let step = 0; step < 18; step += 1) {
        const middle = (low + high) / 2;
        if (bezier(x1, x2, middle) < progress) low = middle;
        else high = middle;
      }
      return bezier(y1, y2, (low + high) / 2);
    },
  };
}

/** Uma curva avulsa, para o que só acontece uma vez, como a abertura. */
export const curveOf = (points, seconds) => curve(...points, seconds);

export const motion = {
  /** Trocas pequenas: cor, símbolo, seleção. */
  gentle: curve(0.42, 0, 0.58, 1, 0.25),
  /** O que muda de lugar ou de tamanho. */
  standard: spring(0.42, 0.12),
  /** Resposta ao dedo. */
  press: spring(0.3, 0.4),
  /** Um bloco que entra na tela. */
  entrance: spring(0.6, 0.2),
  /** Um traço que se desenha do começo ao fim. */
  draw: curve(0.35, 0, 0.2, 1, 1.1),
  /** O ponteiro do mostrador percorrendo o dia. */
  sweep: curve(0.45, 0.05, 0.2, 1, 1.4),
  /** Barras, pontos e anéis que crescem até o valor, passando um pouco do ponto antes de assentar. */
  grow: spring(0.75, 0.28),
  /** Itens que entram em fila dentro de um mesmo desenho; o ritmo de cada um sai de `cascade`. */
  queue: { duration: 900, value: (progress) => progress },
};

/** Espera entre um bloco e o próximo, em milissegundos. */
export const step = 55;
/** Fila mais longa que isto cansa: com muitos itens, a espera entre eles diminui. */
export const longestQueue = 450;

/** Tempo mínimo do molde de carregamento. O painel da prévia pode esticar, para dar tempo de ver. */
let shortestWait = 400;
export const loadingTime = () => shortestWait;
export function setLoadingTime(milliseconds) {
  shortestWait = milliseconds;
}

/**
 * Quanto do item já apareceu quando a fila inteira está em `progress`. Cada um começa um pouco depois do
 * anterior e passa de leve do alvo antes de assentar.
 */
export function cascade(progress, item, count) {
  const share = 0.55;
  const start = count > 1 ? (item / (count - 1)) * (1 - share) : 0;
  const rest = Math.min(1, Math.max(0, (progress - start) / share)) - 1;
  const overshoot = 1.2;
  return 1 + (overshoot + 1) * rest ** 3 + overshoot * rest ** 2;
}

/** Chama `frame` com o andamento, de 0 a 1, até o fim. Devolve a função que interrompe. */
export function animate(timing, frame, done) {
  if (isStill()) {
    frame(1);
    done?.();
    return () => {};
  }
  let handle = 0;
  let begin;
  const tick = (now) => {
    begin ??= now;
    const progress = Math.min(1, (now - begin) / timing.duration);
    frame(progress === 1 ? 1 : timing.value(progress));
    if (progress < 1) handle = requestAnimationFrame(tick);
    else done?.();
  };
  handle = requestAnimationFrame(tick);
  return () => cancelAnimationFrame(handle);
}

// As mesmas curvas para o CSS: --standard e --standard-time, e assim por diante.
const knowsLinear = CSS.supports('transition-timing-function', 'linear(0, 1)');
for (const [name, timing] of Object.entries(motion)) {
  const points = Array.from({ length: 41 }, (_, index) => timing.value(index / 40).toFixed(4));
  root.style.setProperty(`--${name}`, knowsLinear ? `linear(${points.join(', ')})` : 'cubic-bezier(0.2, 0.9, 0.3, 1)');
  root.style.setProperty(`--${name}-time`, `${Math.round(timing.duration)}ms`);
}

setStill(systemIsStill());
