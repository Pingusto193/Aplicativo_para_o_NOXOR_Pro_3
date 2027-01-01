// Confere a prévia em um navegador de verdade: erros, números, cores, toques, teclado, movimento e janelas.
// Uso: node tools/previa/conferir.mjs [parte do nome]
// Requer Python 3 e Playwright com Chromium. Inteira, leva cerca de um minuto.
import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = dirname(fileURLToPath(import.meta.url));
const address = 'http://localhost:8077/';
const tabs = ['hoje', 'sono', 'saude', 'atividade', 'perfil'];
const { scenarios } = JSON.parse(readFileSync(join(here, 'web/dados/catalogo.json'), 'utf8'));

/** Uma conferência por entrada: o nome e o que fazer com a página. `expect` anota o que não bateu. */
const checks = [];
const wanted = process.argv[2] ?? '';
const check = (name, run) => name.includes(wanted) && checks.push({ name, run });

// ---- Ajudas ----

/** Abre a prévia já em uma tela. `calm` espera as entradas terminarem. */
async function open(page, query, { calm = true } = {}) {
  await page.goto(`${address}?opening=no&${query}`);
  await page.waitForFunction(() => document.documentElement.dataset.ready);
  if (calm) await settle(page);
}

/** Espera os moldes saírem e tudo parar de se mexer. */
async function settle(page) {
  await page.waitForTimeout(500);
  await page.waitForFunction(() => !document.querySelector('.skeleton, .skeleton-comet'));
  await page.waitForTimeout(3200);
}

/** O texto como o leitor de tela recebe, sem as rodas de algarismos. */
const read = (page, selector) => page.evaluate((wanted) => {
  const copy = document.querySelector(wanted).cloneNode(true);
  for (const wheels of copy.querySelectorAll('.wheels')) wheels.remove();
  return copy.textContent;
}, selector);

/** Quantos pontos de um desenho têm cada cor pedida. */
async function countColors(page, drawing, names) {
  const shot = await drawing.screenshot();
  return page.evaluate(async ({ data, names }) => {
    const image = new Image();
    image.src = `data:image/png;base64,${data}`;
    await image.decode();
    const context = new OffscreenCanvas(image.width, image.height).getContext('2d');
    context.drawImage(image, 0, 0);
    const { data: points } = context.getImageData(0, 0, image.width, image.height);
    const style = getComputedStyle(document.getElementById('telefone'));
    return names.map((name) => {
      const hex = style.getPropertyValue(name).trim();
      const wanted = [1, 3, 5].map((start) => parseInt(hex.slice(start, start + 2), 16));
      let count = 0;
      for (let at = 0; at < points.length; at += 4) {
        if (wanted.every((value, channel) => Math.abs(points[at + channel] - value) < 6)) count += 1;
      }
      return count;
    });
  }, { data: shot.toString('base64'), names });
}

// ---- Conferências ----

for (const { id } of scenarios) {
  check(`cenário ${id}`, async (page, expect) => {
    for (const tab of tabs) {
      await open(page, `scenario=${id}&tab=${tab}`, { calm: false });
      await page.waitForTimeout(1100);
      const found = await page.evaluate(() => {
        const phone = document.getElementById('telefone');
        return {
          size: phone.innerText.length,
          words: phone.innerText.match(/NaN|undefined|null|Infinity|\[object/g),
          drawings: [...phone.querySelectorAll('svg *')]
            .filter((node) => [...node.attributes].some(({ value }) => /NaN|undefined|Infinity/.test(value))).length,
          isWide: [...phone.querySelectorAll('.scroll')].some((node) => node.scrollWidth > node.clientWidth + 1),
        };
      });
      expect(found.size > 60, `${tab}: quase vazia`);
      expect(!found.words, `${tab}: aparece ${found.words}`);
      expect(found.drawings === 0, `${tab}: ${found.drawings} desenhos com número inválido`);
      expect(!found.isWide, `${tab}: rola de lado`);
    }
  });
}

/** O desenho de cada aba e as cores que ele precisa ter. Só o desenho: os ícones em volta têm as mesmas cores. */
const inks = [
  ['hoje', '.dial', 0, ['--sleep', '--activity', '--heart']],
  ['sono', '.lanes .plot', 0, ['--stage-deep', '--stage-rem', '--stage-light', '--stage-awake']],
  ['saude', '.card-button .plot', 0, ['--heart']],
  ['saude', '.card-button .plot', 1, ['--variability']],
  ['saude', '.card-button .plot', 2, ['--oxygen']],
  ['atividade', '.touchable', 0, ['--activity']],
];
for (const theme of ['dark', 'light']) {
  check(`cores dos gráficos, ${theme}`, async (page, expect) => {
    let shown = null;
    for (const [tab, drawing, place, names] of inks) {
      if (tab !== shown) await open(page, `tab=${tab}&theme=${theme}&motion=reduced`);
      shown = tab;
      const counts = await countColors(page, page.locator(drawing).nth(place), names);
      names.forEach((name, index) => expect(counts[index] > 25, `${tab}: falta ${name} (${counts[index]} pontos)`));
    }
  });
}

check('toque nos gráficos', async (page, expect) => {
  for (const [tab, chart, reading] of [
    ['hoje', '.dial', '.dial-center'], ['atividade', '.touchable', '.readout'], ['sono', '.lanes .plot', '.block-reading'],
  ]) {
    await open(page, `tab=${tab}`);
    const before = await read(page, reading);
    const { x, y, width, height } = await page.locator(chart).first().boundingBox();
    await page.mouse.move(x + width * 0.9, y + height * 0.5);
    await page.waitForTimeout(200);
    expect(await read(page, reading) !== before, `${tab}: passar o dedo não muda a leitura`);
    await page.mouse.move(4, 4);
    await page.waitForTimeout(400);
    expect(await read(page, reading) === before, `${tab}: a leitura não volta`);
  }
});

check('teclado', async (page, expect) => {
  await open(page, 'tab=saude');
  await page.locator('.card-button').first().press('Enter');
  await page.waitForTimeout(800);
  expect(await page.locator('.is-pushed').count() === 1, 'Enter não abre o detalhe');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(800);
  expect(await page.locator('.is-pushed').count() === 0, 'Esc não fecha o detalhe');
  await page.locator('#medir-agora').press('Enter');
  await page.waitForTimeout(800);
  expect(await page.evaluate(() => Boolean(document.activeElement.closest('.sheet'))), 'o foco não entra na folha');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(800);
  expect(await page.locator('.sheet').count() === 0, 'Esc não fecha a folha');
});

for (const motion of ['full', 'reduced']) {
  check(`nada se mexe sozinho, ${motion}`, async (page, expect) => {
    for (const tab of tabs) {
      await open(page, `tab=${tab}&motion=${motion}`);
      if (motion === 'full') await page.waitForTimeout(1600);
      const moving = await page.evaluate(() => document.getAnimations()
        .filter((one) => one.playState === 'running' && one.timeline === document.timeline)
        .map((one) => one.animationName ?? one.transitionProperty ?? 'movimento'));
      expect(moving.length === 0, `${tab}: ${[...new Set(moving)]}`);
      const hidden = await page.evaluate(() => [...document.querySelectorAll('.screen .reveal')].filter((node) => {
        const inner = node.getBoundingClientRect();
        const outer = node.closest('.scroll').getBoundingClientRect();
        return inner.height > 0 && inner.top < outer.bottom - 14 && getComputedStyle(node).opacity < 0.9;
      }).length);
      expect(hidden === 0, `${tab}: ${hidden} blocos não apareceram`);
    }
  });
}

check('abertura e movimento desligado no aparelho', async (page, expect) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto(address);
  await page.waitForFunction(() => document.documentElement.dataset.ready);
  expect(await page.locator('.opening').count() === 0, 'a abertura ficou presa');
  expect(await page.evaluate(() => document.documentElement.dataset.motion) === 'reduced', 'ignora o pedido do aparelho');
  await page.locator('#ligar-animacoes').click();
  await page.locator('#repetir-abertura').click();
  await page.waitForTimeout(700);
  expect(await page.locator('.opening').count() === 1, 'a abertura não se repete');
  await page.waitForTimeout(3200);
  expect(await page.locator('.opening').count() === 0, 'a abertura repetida ficou presa');
});

check('volta para onde estava', async (page, expect) => {
  // Uma imitação da janela do Claude: pede o estado antes de trocar a versão e o devolve na página nova.
  await page.addInitScript(() => {
    const ready = (begin) => begin(JSON.parse(window.name || '{}'));
    window.claude = { hot: { ready, snapshot: (state) => { window.currentState = state; } } };
  });
  await open(page, 'tab=atividade&scenario=lowActivity', { calm: false });
  await page.evaluate(() => { window.name = JSON.stringify(window.currentState()); });
  await page.goto(address);
  await page.waitForFunction(() => document.documentElement.dataset.ready);
  await settle(page);
  const text = await read(page, '#telefone');
  expect(text.includes('Pouca atividade'), 'perde o cenário');
  expect(text.includes('Passos hoje'), 'perde a aba');
});

check('tamanhos de janela', async (page, expect) => {
  for (const [width, height] of [[360, 640], [390, 844], [600, 900], [700, 900], [1024, 700], [1920, 1080]]) {
    await page.setViewportSize({ width, height });
    await open(page, 'tab=hoje', { calm: false });
    const page_width = await page.evaluate(() => document.documentElement.scrollWidth);
    expect(page_width <= width, `${width}×${height}: a página rola de lado (${page_width})`);
  }
});

// ---- Execução ----

const server = spawn('python3', [join(here, 'servidor.py'), new URL(address).port], { stdio: 'ignore' });
await new Promise((resolve) => { setTimeout(resolve, 800); });
const browser = await chromium.launch();
let failures = 0;

async function runNext() {
  const next = checks.shift();
  if (!next) return;
  const problems = [];
  const context = await browser.newContext({ viewport: { width: 1100, height: 960 } });
  const page = await context.newPage();
  page.setDefaultTimeout(10_000);
  page.on('console', (message) => message.type() === 'error' && problems.push(`console: ${message.text()}`));
  page.on('pageerror', (error) => problems.push(`erro: ${error.message}`));
  page.on('requestfailed', (request) => problems.push(`não carregou: ${request.url()}`));
  try {
    await next.run(page, (isRight, problem) => isRight || problems.push(problem));
  } catch (error) {
    problems.push(`parou: ${error.message.split('\n')[0]}`);
  }
  await context.close();
  console.log(`${problems.length === 0 ? '✔' : '✘'} ${next.name}`);
  for (const problem of new Set(problems)) console.log(`    ${problem}`);
  failures += problems.length === 0 ? 0 : 1;
  await runNext();
}

try {
  await Promise.all([1, 2, 3, 4].map(runNext));
} finally {
  await browser.close();
  server.kill();
}
console.log(failures === 0 ? 'Tudo certo.' : `${failures} com problema.`);
process.exitCode = failures === 0 ? 0 : 1;
