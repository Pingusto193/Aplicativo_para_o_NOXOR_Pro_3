import { el, pause, present } from './dom.js';
import { icon } from './icons.js';
import { isStill, loadingTime, motion } from './motion.js';
import { replay, watch } from './reveal.js';

/** As telas dentro do iPhone: abas, telas que se empilham e folhas que sobem. */

const root = document.documentElement;

/** Anima um elemento com um dos ritmos do app; sem movimento, só um aparecer curto. */
export function move(node, frames, timing = 'standard') {
  if (isStill()) {
    return node.animate({ opacity: [frames[0].opacity ?? 0.4, frames.at(-1).opacity ?? 1] }, { duration: 200, fill: 'backwards' });
  }
  return node.animate(frames, {
    duration: motion[timing].duration, fill: 'backwards',
    easing: root.style.getPropertyValue(`--${timing}`) || 'ease-out',
  });
}

/**
 * Uma tela com título e rolagem. O título grande rola com o conteúdo; quando some, aparece pequeno na barra.
 * `back` põe a seta de voltar; `trailing`, um botão à direita.
 */
export function screen({ title, isLarge = true, back, trailing, hasBar = true }, ...children) {
  const content = el('div', { class: 'content' }, ...children);
  const scroll = el('div', { class: 'scroll' }, hasBar && isLarge && el('h1', { class: 'large-title' }, title), content);
  const node = el(
    'section', { class: `screen ${hasBar ? '' : 'no-bar'} ${isLarge ? 'has-large-title' : ''}`, 'aria-label': title },
    el('div', { class: 'glow' }),
    scroll,
    hasBar && el(
      'header', { class: 'title-bar' },
      el('div', { class: 'side' }, back && el('button', { type: 'button', class: 'round press', 'aria-label': 'Voltar', onclick: back }, icon('back'))),
      el('span', { class: 'bar-title' }, title), el('div', { class: 'side is-right' }, trailing)));
  scroll.addEventListener('scroll', () => node.classList.toggle('is-scrolled', scroll.scrollTop > (isLarge ? 44 : 6)), { passive: true });
  watch(scroll);
  node.content = content;
  node.scroll = scroll;
  return node;
}

/** Mostra o molde do que está chegando e, com os dados prontos, troca os dois. */
export async function load(content, skeleton, make) {
  content.replaceChildren(...present([skeleton]));
  await pause(loadingTime());
  content.replaceChildren(...present([make()]));
}

// ---- Abas ----

export function tabs(list, selected) {
  const screens = new Map();
  const views = el('div', { class: 'tab-views' });
  const buttons = list.map((tab) => el(
    'button', { type: 'button', role: 'tab', id: `aba-${tab.id}`, onclick: () => node.open(tab.id) },
    icon(tab.symbol), el('span', {}, tab.title)));
  const bar = el('nav', { class: 'tab-bar', role: 'tablist', 'aria-label': 'Abas' }, buttons);
  const node = el('div', { class: 'tabs' }, views, bar);
  let current = null;

  node.open = (id) => {
    const index = list.findIndex((tab) => tab.id === id);
    buttons.forEach((button, place) => button.setAttribute('aria-selected', place === index));
    bar.style.setProperty('--index', index);
    if (id === current) {
      popAll(screens.get(id));
      return;
    }
    if (current) screens.get(current).hidden = true;
    current = id;
    if (screens.has(id)) {
      const stack = screens.get(id);
      stack.hidden = false;
      // Cada visita à aba repete a entrada da tela, como no app.
      replay(stack.lastElementChild.scroll);
    } else {
      const stack = el('div', { class: 'stack' }, list[index].make());
      screens.set(id, stack);
      views.append(stack);
    }
  };
  node.current = () => current;
  /** Refaz as telas com os dados novos. As que já estão empilhadas na aba aberta continuam por cima. */
  node.refresh = () => {
    for (const [id, stack] of screens) {
      if (id === current) {
        const old = stack.firstElementChild;
        const fresh = list.find((tab) => tab.id === id).make();
        fresh.classList.toggle('is-covered', old.classList.contains('is-covered'));
        old.replaceWith(fresh);
      } else {
        stack.remove();
        screens.delete(id);
      }
    }
  };
  node.open(selected);
  return node;
}

// ---- Telas empilhadas ----

/** Abre uma tela por cima da atual: cresce a partir de `origin`, ou desliza da direita. */
export function push(from, make, origin) {
  const stack = from.closest('.stack');
  const below = stack.lastElementChild;
  const page = make({ back: () => pop(stack) });
  page.classList.add('is-pushed');
  page.origin = origin;
  page.before = document.activeElement;
  stack.append(page);
  if (origin) {
    move(page, [{ clipPath: outline(stack, origin), opacity: 0.2 }, { clipPath: 'inset(0px round 0px)', opacity: 1 }]);
  } else {
    move(page, [{ transform: 'translateX(100%)' }, { transform: 'none' }]);
    move(below, [{ transform: 'none' }, { transform: 'translateX(-28%)' }]);
  }
  setTimeout(() => below.classList.add('is-covered'), isStill() ? 0 : 260);
  page.querySelector('.title-bar button')?.focus({ preventScroll: true });
  return page;
}

/** O contorno do cartão de onde a tela sai, em medidas da própria tela. */
function outline(stack, origin) {
  const outer = stack.getBoundingClientRect();
  const inner = origin.getBoundingClientRect();
  const scale = outer.width / stack.offsetWidth;
  const sides = [inner.top - outer.top, outer.right - inner.right, outer.bottom - inner.bottom, inner.left - outer.left];
  return `inset(${sides.map((side) => `${Math.max(0, side / scale)}px`).join(' ')} round 22px)`;
}

function pop(stack) {
  const page = stack.lastElementChild;
  if (!page?.classList.contains('is-pushed') || page.isLeaving) return;
  page.isLeaving = true;
  const below = page.previousElementSibling;
  below.classList.remove('is-covered');
  page.before?.focus?.({ preventScroll: true });
  const leaving = page.origin?.isConnected
    ? move(page, [{ clipPath: 'inset(0px round 0px)', opacity: 1 }, { clipPath: outline(stack, page.origin), opacity: 0 }])
    : move(page, [{ transform: 'none', opacity: 1 }, { transform: 'translateX(100%)', opacity: 1 }]);
  if (!page.origin) move(below, [{ transform: 'translateX(-28%)' }, { transform: 'none' }]);
  leaving.onfinish = () => page.remove();
}

function popAll(stack) {
  if (stack.childElementCount > 1) pop(stack);
  else stack.lastElementChild.scroll.scrollTo({ top: 0, behavior: isStill() ? 'auto' : 'smooth' });
}

// ---- Folhas ----

const layers = document.getElementById('folhas');

/** Só o que está por cima recebe toques e teclado. */
function arrange() {
  const open = [...layers.children].filter((layer) => !layer.isLeaving);
  const places = [document.getElementById('palco'), document.getElementById('faixa'), ...open];
  places.forEach((place, index) => {
    place.inert = open.length > 0 && index < places.length - 1;
  });
}

function cover(layer, close) {
  layer.close = close;
  layers.append(layer);
  arrange();
}

/** Devolve falso se a camada já estava saindo. */
function uncover(layer) {
  if (layer.isLeaving) return false;
  layer.isLeaving = true;
  arrange();
  return true;
}

/** Tira todas as folhas de uma vez, quando a tela inteira vai mudar. */
export function removeSheets() {
  layers.replaceChildren();
  arrange();
}

// Esc fecha o que estiver por cima, mesmo que o foco esteja no painel ao lado.
addEventListener('keydown', (event) => {
  if (event.key !== 'Escape') return;
  const layer = [...layers.children].findLast((item) => !item.isLeaving);
  const stack = document.querySelector('.stack:not([hidden])');
  if (layer) layer.close();
  else if (stack) pop(stack);
});

/** Folha que sobe do fundo. `size`: `large` cobre quase tudo; `medium`, metade. */
export function sheet({ title, size = 'large', closing = 'Fechar', onclose }, make) {
  const before = document.activeElement;
  const close = () => {
    if (!uncover(layer)) return;
    onclose?.();
    move(shade, [{ opacity: 1 }, { opacity: 0 }]);
    move(panel, [{ transform: 'none', opacity: 1 }, { transform: 'translateY(105%)', opacity: isStill() ? 0 : 1 }]).onfinish = () => {
      layer.remove();
      before?.focus?.({ preventScroll: true });
    };
  };
  const shade = el('div', { class: 'shade', onclick: close });
  const content = el('div', { class: 'content' });
  const scroll = el('div', { class: 'scroll' }, content);
  const button = el('button', { type: 'button', class: `capsule press ${closing === 'Fechar' ? '' : 'is-confirm'}`, onclick: close }, closing);
  const panel = el(
    'section', { class: `sheet is-${size}`, role: 'dialog', 'aria-modal': 'true', 'aria-label': title },
    el('header', { class: 'title-bar' },
      el('div', { class: 'side' }, closing === 'Fechar' && button), el('span', { class: 'bar-title' }, title),
      el('div', { class: 'side is-right' }, closing !== 'Fechar' && button)),
    scroll);
  const layer = el('div', { class: 'sheet-layer' }, shade, panel);
  scroll.addEventListener('scroll', () => panel.classList.toggle('is-scrolled', scroll.scrollTop > 6), { passive: true });
  content.append(...present([make({ close, content })]));
  cover(layer, close);
  watch(scroll);
  move(shade, [{ opacity: 0 }, { opacity: 1 }], 'gentle');
  move(panel, [{ transform: 'translateY(105%)' }, { transform: 'none' }], 'entrance');
  button.focus({ preventScroll: true });
  return { close, content };
}

/** Pergunta curta antes de algo que a pessoa pode não querer. */
export function ask({ title, message, action, run }) {
  const close = () => {
    if (!uncover(layer)) return;
    move(box, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(0.94)' }]);
    move(shade, [{ opacity: 1 }, { opacity: 0 }]).onfinish = () => layer.remove();
  };
  const choose = (text, kind, next) => el('button', {
    type: 'button', class: `action ${kind} press`,
    onclick() {
      close();
      next?.();
    },
  }, text);
  const cancel = choose('Cancelar', 'secondary');
  const shade = el('div', { class: 'shade', onclick: close });
  const box = el(
    'div', { class: 'question', role: 'alertdialog', 'aria-modal': 'true', 'aria-label': title },
    el('b', {}, title), el('p', { class: 'note' }, message), choose(action, 'secondary is-critical', run), cancel);
  const layer = el('div', { class: 'sheet-layer' }, shade, box);
  cover(layer, close);
  move(shade, [{ opacity: 0 }, { opacity: 1 }], 'gentle');
  move(box, [{ opacity: 0, transform: 'scale(1.12)' }, { opacity: 1, transform: 'none' }]);
  cancel.focus({ preventScroll: true });
}

/** Os valores de um gráfico em forma de tabela: nenhum valor depende de acertar o toque. */
export function valuesSheet({ title, subtitle, rows }) {
  sheet({ title, size: 'medium' }, () => [
    el('p', { class: 'list-header' }, subtitle),
    el('div', { class: 'list', role: 'list' }, rows.map((row) => el(
      'div', { class: 'row is-value', role: 'listitem' }, el('span', {}, row.label),
      el('span', { class: 'values' }, el('b', {}, row.value), row.detail && el('span', { class: 'caption' }, row.detail))))),
  ]);
}
