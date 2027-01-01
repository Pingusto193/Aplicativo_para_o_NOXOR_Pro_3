import { pause } from './dom.js';

/**
 * O que a prévia sabe: o cenário aberto, as preferências e a situação da pulseira simulada. Os dados são os do
 * modo demonstração do app, calculados pelo próprio BandKit (gerar_dados.sh).
 */
export const store = {
  catalog: null,
  /** Nome do cenário escolhido; aparece na faixa do alto. */
  scenario: null,
  data: null,
  settings: { name: '', appearance: 'dark', unit: 'kilometers', steps: 8000, sleepMinutes: 480 },
  band: null,
  hasCelebrated: false,
};

const files = new Map();

async function read(name) {
  if (!files.has(name)) {
    files.set(name, fetch(`dados/${name}.json`, { cache: 'no-cache' }).then((reply) => {
      if (!reply.ok) throw new Error(`dados/${name}.json: ${reply.status}`);
      return reply.json();
    }));
  }
  return files.get(name);
}

export async function loadCatalog() {
  store.catalog = await read('catalogo');
}

/** Abre um cenário e põe a pulseira simulada na situação em que ele começa. */
export async function openScenario(id) {
  const [data] = await Promise.all([read(id), pause(500)]);
  store.scenario = store.catalog.scenarios.find((scenario) => scenario.id === id);
  store.data = data;
  store.hasCelebrated = false;
  setBand(startingBand(data.band));
}

/** O que a pulseira simulada entrega a quem a conecta pela primeira vez: o dia comum. */
export async function receiveFirstSync() {
  store.data = await read('typicalDay');
}

// ---- Pulseira simulada ----

function startingBand({ name, battery, isAway, lastSync }) {
  const kind = !name ? 'none' : isAway ? 'away' : 'completed';
  return { kind, name, battery, lastSync, allowsClock: null, verdict: kind === 'completed' };
}

const listeners = new Set();

/** Mantém uma parte da tela em dia com a pulseira, enquanto ela existir. */
export function onBand(node, render) {
  const listener = { node, render, wasShown: false };
  listeners.add(listener);
  render(store.band);
  return node;
}

export function setBand(changes) {
  store.band = { ...store.band, ...changes };
  for (const listener of listeners) {
    if (listener.node.isConnected) listener.wasShown = true;
    else if (listener.wasShown) {
      listeners.delete(listener);
      continue;
    }
    listener.render(store.band);
  }
}

/** Situação da pulseira em símbolo, tom e textos, iguais aos de BandPresentation.swift. */
export function presentation(band) {
  const updated = band.lastSync && `Atualizado ${band.lastSync}`;
  const radio = { symbol: 'radio', tone: 'secondary', isWorking: true };
  return {
    completed: {
      symbol: 'check-circle', tone: 'positive', title: 'Sincronização concluída', detail: 'Dados atualizados.', summary: updated,
    },
    syncing: {
      symbol: 'sync', tone: 'secondary', isWorking: true, title: 'Sincronizando', detail: band.category ?? 'Preparando',
      summary: 'Sincronizando', progress: band.progress,
    },
    connecting: { ...radio, title: 'Conectando', detail: 'Estabelecendo a ligação.', summary: 'Conectando' },
    identifying: { ...radio, title: 'Identificando protocolo', detail: 'Conferindo serviços e respostas.', summary: 'Conectando' },
    none: {
      symbol: 'plus-circle', tone: 'secondary', title: 'Desconectado', detail: 'Nenhuma pulseira escolhida.', summary: 'Conectar pulseira',
    },
    paused: {
      symbol: 'pause-circle', tone: 'secondary', title: 'Desconectado', detail: 'Você desconectou a pulseira.',
      summary: updated ?? 'Desconectada por você',
    },
    away: {
      symbol: 'no-signal', tone: 'caution', title: 'Desconectado',
      detail: 'Reconecta sozinha quando a pulseira estiver por perto.',
      summary: updated ? `Fora de alcance · a${updated.slice(1)}` : 'Fora de alcance',
    },
  }[band.kind];
}

/** Lê cada categoria na ordem do app. Para no meio se a pulseira for desconectada. */
export async function synchronize() {
  const { categories } = store.catalog;
  for (const [index, category] of categories.entries()) {
    setBand({ kind: 'syncing', category, progress: index / categories.length });
    await pause(420);
    if (store.band.kind !== 'syncing') return false;
  }
  setBand({ kind: 'syncing', progress: 1 });
  await pause(350);
  if (store.band.kind !== 'syncing') return false;
  setBand({ kind: 'completed', lastSync: 'agora', category: undefined, progress: undefined });
  return true;
}

/** Liga, confere e sincroniza. Devolve falso se a pessoa cancelar. */
export async function connectBand() {
  setBand({ kind: 'connecting', name: 'Pulseira simulada' });
  await pause(1100);
  if (store.band.kind !== 'connecting') return false;
  setBand({ kind: 'identifying' });
  await pause(1300);
  if (store.band.kind !== 'identifying') return false;
  setBand({ battery: 76, verdict: true });
  return synchronize();
}
