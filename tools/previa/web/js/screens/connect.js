import { el, pause } from '../dom.js';
import { dataFlow, progressLine, radar, spinner } from '../effects.js';
import { icon } from '../icons.js';
import { button, card, divided, statusLabel } from '../pieces.js';
import { queued, reveal } from '../reveal.js';
import { move, sheet } from '../stage.js';
import { connectBand, onBand, receiveFirstSync, setBand, store } from '../store.js';

/** Conexão guiada com a pulseira simulada: preparar, buscar, identificar e sincronizar. */
export function connectSheet(finished) {
  let isSearching = false;
  let isNew = false;
  sheet({
    title: 'Conectar pulseira',
    onclose() {
      isSearching = false;
      if (isNew) finished();
    },
  }, ({ close }) => {
    const holder = el('div', { class: 'content-part is-wide' });
    const show = (...nodes) => holder.replaceChildren(...nodes);
    const search = async () => {
      isSearching = true;
      const found = el('div', { class: 'content-part' });
      const busy = button('Buscando…', () => {});
      busy.setBusy(true, 'Buscando…');
      const waiting = el('div', { class: 'searching' }, radar(), el('p', { class: 'body-note' }, 'Procurando aparelhos por perto'));
      show(waiting, found, busy);
      move(waiting, [{ opacity: 0, transform: 'scale(0.9)' }, { opacity: 1, transform: 'none' }]);
      await pause(1400);
      if (!isSearching) return;
      found.append(deviceCard('Pulseira simulada', 'Provável pulseira', 4, connect));
      await pause(900);
      if (!isSearching) return;
      found.append(otherDevices());
      await pause(4200);
      if (!isSearching) return;
      isSearching = false;
      waiting.remove();
      busy.replaceWith(button('Buscar de novo', search, { id: 'buscar' }));
    };
    const connect = async () => {
      isSearching = false;
      show(progress(() => {
        setBand({ kind: 'none', name: undefined, battery: undefined });
        prepare();
      }));
      if (!await connectBand()) return;
      if (store.data.today.isEmpty) {
        isNew = true;
        await receiveFirstSync();
      }
      holder.lastElementChild.replaceWith(
        compatibilityCard(), ...(store.band.allowsClock === null ? [clockCard()] : []),
        reveal(button('Concluir', close, { id: 'concluir-conexao' })));
    };
    const prepare = () => show(
      preparation(), el('p', { class: 'note' }, 'O app só lê medições. Não atualiza o firmware, não apaga nada e não restaura a pulseira.'),
      button('Buscar pulseira', search, { id: 'buscar' }));
    prepare();
    return [
      statusLabel({ text: 'Demonstração: os aparelhos abaixo são simulados', symbol: 'masks', tone: 'caution' }), holder,
    ];
  });
}

// ---- Busca ----

function preparation() {
  const steps = [
    'Feche o QWatch Pro. A pulseira conversa com um app por vez.',
    'Deixe a pulseira no pulso ou ao lado do iPhone, com bateria.',
    'Se o iOS perguntar, permita o uso do Bluetooth.',
  ];
  return card(
    el('h3', { class: 'section' }, 'Antes de buscar'),
    el('ol', { class: 'steps' }, steps.map((step, index) => queued(el('li', {}, step), index))));
}

function deviceCard(name, hint, level, connect) {
  const node = el(
    'button', { type: 'button', class: 'card device', id: connect && 'dispositivo-pulseira', disabled: !connect, onclick: connect },
    el('span', { class: 'stack-tiny' }, el('b', {}, name), el('span', { class: 'note' }, hint)),
    el('span', { class: 'bars', role: 'img', 'aria-label': `Sinal ${level} de 4` },
      [1, 2, 3, 4].map((bar) => el('i', { class: bar <= level ? 'is-on' : '', style: { height: `${4 + bar * 3}px` } }))),
    el('span', { class: 'link-text' }, 'Conectar'));
  requestAnimationFrame(() => move(node, [{ opacity: 0, transform: 'translateY(-24px)' }, { opacity: 1, transform: 'none' }], 'entrance'));
  return node;
}

function otherDevices() {
  const list = el('div', { hidden: true }, deviceCard('Outro aparelho simulado', 'Tipo desconhecido', 2));
  const node = el('div', { class: 'fades' }, el(
    'button', {
      type: 'button', class: 'disclosure', 'aria-expanded': 'false',
      onclick() {
        list.hidden = !list.hidden;
        this.setAttribute('aria-expanded', !list.hidden);
        if (!list.hidden) move(list, [{ opacity: 0, transform: 'translateY(-12px)' }, { opacity: 1, transform: 'none' }]);
      },
    }, 'Outros aparelhos por perto (1)', icon('forward')), list);
  return node;
}

// ---- Conexão ----

/** As três etapas, com os dados andando entre o iPhone e a pulseira. */
function progress(cancel) {
  const flow = dataFlow();
  const line = progressLine();
  const rows = [
    stepRow('Conectar', 'Ligação Bluetooth com a pulseira'),
    stepRow('Identificar', 'Conferir serviços e uma resposta válida de bateria'),
    stepRow('Sincronizar', 'Trazer o histórico guardado na pulseira'),
  ];
  const node = card(flow, divided(), ...rows, line);
  const holder = el('div', { class: 'content-part is-wide' }, node, button('Cancelar', cancel, { kind: 'secondary' }));
  onBand(node, (band) => {
    const stage = { connecting: 0, identifying: 1, syncing: 2 }[band.kind] ?? 3;
    flow.setMode(stage < 2 ? 'calling' : stage === 2 ? 'receiving' : 'done');
    rows.forEach((row, index) => row.setState(index < stage ? 'done' : index === stage ? 'current' : 'waiting'));
    if (band.kind === 'syncing' && band.category) rows[2].setDetail(`Lendo: ${band.category}`);
    if (stage === 3) rows[2].setDetail('Histórico guardado neste iPhone');
    line.hidden = band.kind !== 'syncing';
    if (band.progress !== undefined) line.setLevel(band.progress);
  });
  return holder;
}

const stepNames = { done: 'concluído', current: 'em andamento', waiting: 'aguardando' };

function stepRow(title, detail) {
  const mark = el('span', { class: 'step-mark' });
  const note = el('span', { class: 'note' }, detail);
  const state = el('span', { class: 'spoken' });
  const node = el('div', { class: 'step-row' }, mark, el('span', { class: 'stack-tiny' }, el('b', {}, title), note), state);
  let shown = null;
  node.setState = (next) => {
    if (next === shown) return;
    shown = next;
    node.dataset.state = next;
    state.textContent = stepNames[next];
    mark.replaceChildren(next === 'current' ? spinner(22) : el('span', { class: 'pops' }, icon(next === 'done' ? 'check-circle' : 'circle')));
  };
  node.setDetail = (text) => {
    if (note.textContent !== text) note.replaceChildren(el('span', { class: 'fades' }, text));
  };
  return node;
}

/** Veredito e as evidências que levaram a ele. */
export function compatibilityCard() {
  const { verdict, checks } = store.catalog;
  return card(
    el('h3', { class: 'verdict' }, el('span', { class: 'bounces' }, icon('seal-fill')), verdict),
    checks.map((check, index) => queued(el(
      'div', { class: 'check' }, icon('check'),
      el('span', { class: 'stack-tiny' }, el('span', {}, check.title), el('span', { class: 'caption' }, check.evidence))), index)));
}

/** Pedido de autorização para a única configuração que o app altera na pulseira. */
function clockCard() {
  const answer = (allowsClock) => {
    setBand({ allowsClock });
    move(node, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(0.94)' }]).onfinish = () => node.remove();
  };
  const node = card(
    el('h3', { class: 'with-icon strong' }, icon('history'), 'Acertar o relógio da pulseira?'),
    el('p', { class: 'body-note' }, 'O relógio dela define o horário de cada medição. Se estiver errado, o seu histórico fica deslocado. Esta é a única configuração que o app muda, e só com a sua autorização.'),
    el('div', { class: 'pair' },
      button('Agora não', () => answer(false), { kind: 'secondary' }), button('Acertar', () => answer(true), { id: 'acertar-relogio' })));
  return node;
}
