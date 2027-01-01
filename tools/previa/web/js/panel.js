import { el } from './dom.js';
import { icon } from './icons.js';
import { systemIsStill } from './motion.js';
import { button, segments } from './pieces.js';
import { store } from './store.js';

/** Controles da prévia, que não existem no app. `view` guarda as escolhas; `act` aplica cada uma. */
export function panel(view, act) {
  const field = (label, control) => el('div', { class: 'field' }, el('span', {}, label), control);
  const scenario = el(
    'select', { id: 'cenario', 'aria-label': 'Cenário', onchange() { act.changeScenario(this.value); } },
    store.catalog.scenarios.map(({ id, title }) => el('option', { value: id, selected: id === store.scenario?.id }, title)));
  const choice = (label, options, selected, choose) => field(
    label, segments(label, options.map(([id, title]) => ({ id, title })), selected, choose));
  return [
    el('div', { class: 'stack-small' }, el('h2', {}, 'Prévia do app'),
      el('p', { class: 'lead' }, 'Cópia das telas do aplicativo para ver e testar aqui. Os dados são inventados e nada daqui chega ao iPhone.')),
    view.motion === 'auto' && systemIsStill() && motionNotice(act),
    field('Cenário', el('div', { class: 'select' }, scenario, icon('choose'))),
    choice('Tema', [['dark', 'Escuro'], ['light', 'Claro']], store.settings.appearance, act.setAppearance),
    el('div', { class: 'field only-framed' }, el('span', {}, 'Aparelho'), segments(
      'Aparelho', [{ id: 'large', title: 'iPhone 17 Pro' }, { id: 'small', title: 'iPhone SE' }], view.device, act.setDevice)),
    choice('Animações', [['auto', 'Automáticas'], ['full', 'Sempre'], ['reduced', 'Reduzidas']], view.motion, act.setMotion),
    choice('Carregamento', [['normal', 'Normal'], ['slow', 'Demorado']], view.loading, act.setLoading),
    button('Repetir a abertura', act.replayOpening, { kind: 'secondary', id: 'repetir-abertura' }),
    // Espaço para a página acrescentar algo seu, como o caminho para as fotos do app.
    document.getElementById('extras')?.content.cloneNode(true),
  ].filter(Boolean);
}

/** Com as animações do aparelho desligadas, a prévia também fica parada. Isso precisa estar à vista. */
function motionNotice(act) {
  return el(
    'div', { class: 'notice', role: 'note' },
    'As animações deste aparelho estão desligadas, e a prévia respeita isso.',
    el('button', { type: 'button', id: 'ligar-animacoes', onclick: () => act.setMotion('full') }, 'Ligar só aqui'));
}
