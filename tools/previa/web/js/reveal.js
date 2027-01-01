import { isStill, longestQueue, step } from './motion.js';

/**
 * Entrada dos blocos na tela, como em Reveal.swift: cada um aparece com um movimento curto quando é alcançado
 * pela rolagem, um depois do outro, e avisa os gráficos de dentro que já podem se desenhar.
 */

/** O que fazer com cada desenho quando o bloco dele entra (`play`) ou volta ao começo (`reset`). */
const drawings = new WeakMap();
const watchers = new WeakMap();

/** Falso enquanto a abertura cobre as telas: nada se anima escondido. */
let isStageOpen = true;
let waiting = [];

export function closeStage() {
  isStageOpen = false;
}

export function openStage() {
  isStageOpen = true;
  const blocks = waiting;
  waiting = [];
  enqueue(blocks);
}

/** Marca um bloco para entrar na tela. `rise` sobe; `slide` vem do lado, para linhas de lista. */
export function reveal(node, style = 'rise') {
  node.classList.add('reveal', style);
  return node;
}

/** Item de uma lista dentro de um bloco: entra na vez dele. */
export function queued(node, index) {
  node.classList.add('queued');
  node.style.setProperty('--order', Math.min(index, 8));
  return node;
}

/** Registra um desenho, para o bloco em volta mandar nele. */
export function draws(node, drawing) {
  node.dataset.draws = '';
  drawings.set(node, drawing);
  return node;
}

function drawingsOf(block) {
  return [block, ...block.querySelectorAll('[data-draws]')]
    .filter((node) => drawings.has(node) && node.closest('.reveal') === block)
    .map((node) => drawings.get(node));
}

function start(block) {
  if (!block.isConnected || block.classList.contains('is-in')) return;
  block.classList.add('is-in');
  for (const drawing of drawingsOf(block)) drawing.play();
}

function enqueue(blocks) {
  if (!isStageOpen) {
    waiting.push(...blocks);
    return;
  }
  const places = blocks.map((block) => ({ block, place: block.getBoundingClientRect() }));
  places.sort((a, b) => a.place.top - b.place.top || a.place.left - b.place.left);
  const gap = isStill() ? 0 : Math.min(step, longestQueue / places.length);
  places.forEach(({ block }, index) => setTimeout(start, index * gap, block));
}

/** Passa a cuidar dos blocos de uma tela, inclusive dos que chegarem depois. */
export function watch(scroll) {
  const sight = new IntersectionObserver(
    (entries) => {
      const arrived = entries.filter((entry) => entry.isIntersecting).map((entry) => entry.target);
      for (const block of arrived) sight.unobserve(block);
      if (arrived.length > 0) enqueue(arrived);
    },
    // Uma ponta do bloco precisa aparecer de verdade para ele começar a entrar.
    { root: scroll, rootMargin: '0px 0px -12px 0px' });
  const follow = (node) => {
    if (!(node instanceof Element)) return;
    for (const block of [node, ...node.querySelectorAll('.reveal')]) {
      if (block.classList.contains('reveal') && !block.classList.contains('is-in')) sight.observe(block);
    }
  };
  follow(scroll);
  const arrivals = new MutationObserver((records) => {
    for (const record of records) record.addedNodes.forEach(follow);
  });
  arrivals.observe(scroll, { childList: true, subtree: true });
  watchers.set(scroll, { follow });
}

/** Repete as entradas de uma tela, como quando a pessoa volta a uma aba. */
export function replay(scroll) {
  const blocks = [...scroll.querySelectorAll('.reveal.is-in')];
  scroll.classList.add('is-resetting');
  for (const block of blocks) {
    block.classList.remove('is-in');
    for (const drawing of drawingsOf(block)) drawing.reset();
  }
  // Obriga o navegador a desenhar tudo escondido antes de a entrada recomeçar.
  void scroll.offsetWidth;
  scroll.classList.remove('is-resetting');
  for (const block of blocks) watchers.get(scroll)?.follow(block);
}

/** Faz algo quando o bloco em volta já entrou e os gráficos dele terminaram de se desenhar. */
export function afterReveal(node, action) {
  let timer = 0;
  return draws(node, {
    play() {
      timer = setTimeout(action, 950);
    },
    reset() {
      clearTimeout(timer);
    },
  });
}
