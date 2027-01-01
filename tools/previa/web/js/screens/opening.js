import { dayMark } from '../charts/daymark.js';
import { el, pause } from '../dom.js';
import { animate, curveOf, isStill } from '../motion.js';
import { openStage } from '../reveal.js';
import { store } from '../store.js';

/**
 * Abertura: o mostrador se desenha, o nome aparece e a tela se abre por dentro dele. Tocar pula. Se o app ainda
 * não estiver pronto, um cometa continua girando até `ready` se resolver.
 */
export async function playOpening(host, ready) {
  const mark = dayMark(220);
  const letters = [...store.catalog.name].map((letter, index) => el('span', { style: { '--order': index } }, letter));
  const name = el('div', { class: 'opening-name', 'aria-hidden': 'true' }, letters);
  const node = el('div', { class: 'opening', role: 'img', 'aria-label': `Abrindo ${store.catalog.name}` }, mark, name);
  const skip = new Promise((resolve) => { node.addEventListener('click', resolve, { once: true }); });
  host.append(node);

  let isReady = false;
  ready.then(() => { isReady = true; });
  const play = async () => {
    await pause(60);
    animate(curveOf([0.4, 0, 0.15, 1], 1.2), mark.draw);
    await pause(isStill() ? 0 : 450);
    name.classList.add('is-in');
    await pause(isStill() ? 540 : 900);
  };
  await Promise.race([play(), skip]);
  if (!isReady) mark.setWaiting(true);
  await ready;

  // As telas de baixo começam a se animar enquanto esta sai.
  openStage();
  const leave = { duration: isStill() ? 200 : 420, easing: 'ease-in', fill: 'forwards' };
  if (!isStill()) {
    mark.animate({ transform: ['none', 'scale(5)'], opacity: [1, 0] }, leave);
    name.animate({ transform: ['none', 'translateY(60px)'], opacity: [1, 0] }, leave);
  }
  await node.animate({ opacity: [1, 0] }, leave).finished;
  node.remove();
}
