import { el, pause } from './dom.js';
import { dragScroll } from './drag.js';
import { battery, icon } from './icons.js';
import { isStill, setLoadingTime, setStill, systemIsStill } from './motion.js';
import { panel } from './panel.js';
import { keepPlace, savedState } from './reload.js';
import { closeStage } from './reveal.js';
import { move, removeSheets, sheet, tabs } from './stage.js';
import { loadCatalog, openScenario, store } from './store.js';
import { activityScreen } from './screens/activity.js';
import { connectSheet } from './screens/connect.js';
import { healthScreen } from './screens/health.js';
import { playOpening } from './screens/opening.js';
import { profileScreen } from './screens/profile.js';
import { sleepScreen } from './screens/sleep.js';
import { todayScreen } from './screens/today.js';
import { welcomeScreen } from './screens/welcome.js';

/** Liga tudo: o iPhone, as telas dentro dele e o painel ao lado. */

const phone = document.getElementById('telefone');
const slot = document.getElementById('vaga');
const stage = document.getElementById('palco');
const bannerHost = document.getElementById('faixa');
const aside = document.getElementById('painel');

/** Escolhas do painel. O endereço pode trazer outras, para abrir direto em uma tela. */
const view = { tab: 'hoje', scenario: 'typicalDay', motion: 'auto', loading: 'normal', device: 'large', opening: 'yes' };
Object.assign(view, Object.fromEntries(new URLSearchParams(location.search)));
const saved = await savedState();
Object.assign(view, saved.view);

/** As abas abertas, ou nulo nas boas-vindas. */
let main = null;

// ---- Telas ----

const actions = {
  openTab: (id) => main.open(id),
  connect: () => connectSheet(actions.refresh),
  refresh: () => main?.refresh(),
  applyAppearance() {
    applyAppearance();
    renderPanel();
  },
  async changeScenario(id) {
    await openScenario(id);
    renderBanner();
    renderPanel();
    actions.refresh();
  },
  leave: () => showWelcome(),
  openPanel: () => sheet({ title: 'Ajustes da prévia', closing: 'Pronto' }, ({ close }) =>
    el('div', { class: 'panel' }, panel(view, { ...controls, replayOpening: () => { close(); controls.replayOpening(); } }))),
};

const tabList = [
  { id: 'hoje', title: 'Hoje', symbol: 'today', make: () => todayScreen(actions) },
  { id: 'sono', title: 'Sono', symbol: 'moon', make: () => sleepScreen(actions) },
  { id: 'saude', title: 'Saúde', symbol: 'heart', make: () => healthScreen(actions) },
  { id: 'atividade', title: 'Atividade', symbol: 'walk', make: () => activityScreen(actions) },
  { id: 'perfil', title: 'Perfil', symbol: 'person', make: () => profileScreen(actions) },
];

function swap(next) {
  const old = [...stage.children];
  removeSheets();
  stage.append(next);
  for (const node of old) node.remove();
  move(next, [{ opacity: 0 }, { opacity: 1 }]);
}

function showTabs(selected) {
  renderBanner();
  main = tabs(tabList, selected);
  swap(main);
}

function showWelcome() {
  main = null;
  bannerHost.replaceChildren();
  swap(welcomeScreen({
    async begin() {
      await openScenario('noData');
      renderPanel();
      showTabs('hoje');
    },
    async explore() {
      await openScenario('typicalDay');
      renderPanel();
      showTabs('hoje');
    },
  }));
}

/** Lembrete permanente de que nada na tela veio de uma pulseira. */
function renderBanner() {
  const name = el('span', { class: 'scenario' }, store.scenario.title);
  const current = bannerHost.querySelector('.scenario');
  if (current) {
    current.replaceWith(name);
    return;
  }
  bannerHost.replaceChildren(el(
    'div', { class: 'demo-banner', role: 'note' }, el('span', { class: 'symbol' }, icon('masks')),
    el('div', { class: 'texts' }, el('b', {}, 'Dados demonstrativos'), name),
    el('button', { type: 'button', id: 'sair-demonstracao', 'aria-label': 'Sair da demonstração', onclick: actions.leave }, 'Sair')));
}

// ---- Painel ----

const controls = {
  async changeScenario(id) {
    const tab = main?.current() ?? 'hoje';
    await openScenario(id);
    showTabs(tab);
  },
  setAppearance(choice) {
    store.settings.appearance = choice;
    applyAppearance();
    if (main?.current() === 'perfil') main.refresh();
  },
  setDevice(device) {
    view.device = device;
    applyDevice();
    if (!main) showWelcome();
  },
  setMotion(choice) {
    view.motion = choice;
    applyMotion();
    renderPanel();
  },
  setLoading(choice) {
    view.loading = choice;
    setLoadingTime(choice === 'slow' ? 4000 : 400);
  },
  replayOpening: () => open(pause(view.loading === 'slow' ? 4000 : 600)),
};

function renderPanel() {
  aside.replaceChildren(...panel(view, controls));
}

const systemIsDark = matchMedia('(prefers-color-scheme: dark)');

function applyAppearance() {
  const { appearance } = store.settings;
  phone.dataset.appearance = appearance === 'system' ? (systemIsDark.matches ? 'dark' : 'light') : appearance;
}

/** A página em volta segue o computador, ou o tema que o Claude informar. */
function applyPageColors() {
  const given = document.documentElement.dataset.theme;
  document.body.dataset.appearance = given ?? (systemIsDark.matches ? 'dark' : 'light');
  applyAppearance();
}

function applyMotion() {
  setStill(view.motion === 'auto' ? systemIsStill() : view.motion === 'reduced');
}

/** Encolhe o iPhone para caber inteiro na janela. */
function applyDevice() {
  slot.dataset.device = view.device;
  if (innerWidth < 480) {
    slot.style.removeProperty('--scale');
    return;
  }
  const hasPanelBeside = innerWidth >= 680;
  const width = innerWidth - 40 - (hasPanelBeside ? 344 : 0);
  slot.style.setProperty('--scale', Math.min(
    1, width / phone.offsetWidth, Math.max(0.6, (innerHeight - 40) / phone.offsetHeight)).toFixed(4));
}

// ---- Partida ----

async function open(ready) {
  closeStage();
  await playOpening(phone, ready.then(() => showTabs(main?.current() ?? view.tab)));
}

systemIsDark.addEventListener('change', applyPageColors);
new MutationObserver(applyPageColors).observe(document.documentElement, { attributeFilter: ['data-theme'] });
addEventListener('resize', applyDevice);
matchMedia('(prefers-reduced-motion: reduce)').addEventListener('change', () => {
  applyMotion();
  renderPanel();
});
// Com o mouse, a tela rola arrastando, como com o dedo.
new MutationObserver((records) => {
  for (const { addedNodes } of records) {
    for (const node of addedNodes) {
      if (node instanceof Element) node.parentElement?.querySelectorAll('.scroll:not([data-drags])').forEach((scroll) => {
        scroll.dataset.drags = '';
        dragScroll(scroll, 'y');
      });
    }
  }
}).observe(phone, { childList: true, subtree: true });

/** A hora é a mesma dos dados: 21h10 do dia inventado. */
document.getElementById('estado').append(
  el('span', { class: 'time' }, '21:10'), el('span', { class: 'island' }),
  el('span', { class: 'radios' }, icon('signal'), icon('wifi'), battery(100)));

await loadCatalog();
Object.assign(store.settings, saved.settings);
if (view.theme) store.settings.appearance = view.theme;
applyPageColors();
applyMotion();
applyDevice();
controls.setLoading(view.loading);

const ready = openScenario(view.scenario);
ready.then(renderPanel);
if (view.opening === 'yes') await open(ready);
else await ready.then(() => (view.tab === 'boas-vindas' ? showWelcome() : showTabs(view.tab)));

keepPlace(() => ({
  view: { ...view, tab: main?.current() ?? 'boas-vindas', scenario: store.scenario.id, opening: 'no' }, settings: store.settings,
}));
document.documentElement.dataset.ready = isStill() ? 'still' : 'moving';
