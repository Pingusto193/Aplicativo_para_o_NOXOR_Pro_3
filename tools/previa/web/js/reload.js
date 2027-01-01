import { pause } from './dom.js';

/**
 * Quando a prévia muda, a página se recarrega e volta para onde a pessoa estava. No computador, quem avisa é o
 * servidor local; na janela do Claude, a própria janela troca a versão e devolve o que foi guardado.
 */

const key = 'previa';
const claude = window.claude?.hot;

/** O que foi guardado antes de recarregar. */
export async function savedState() {
  if (claude) {
    const given = claude.ready ? new Promise((resolve) => { claude.ready(resolve); }) : claude.data;
    return (await Promise.race([given, pause(1500)])) ?? {};
  }
  try {
    const text = sessionStorage.getItem(key);
    sessionStorage.removeItem(key);
    return JSON.parse(text) ?? {};
  } catch {
    return {};
  }
}

export function keepPlace(currentState) {
  claude?.snapshot?.(currentState);
  if (['localhost', '127.0.0.1'].includes(location.hostname)) watchFiles(currentState);
}

function watchFiles(currentState) {
  let version = null;
  const check = async () => {
    try {
      const reply = await fetch('/__versao');
      if (!reply.ok) return;
      const next = await reply.text();
      if (version !== null && next !== version) {
        sessionStorage.setItem(key, JSON.stringify(currentState()));
        location.reload();
        return;
      }
      version = next;
    } catch {
      // O servidor pode ter sido fechado; quando voltar, a prévia continua de onde parou.
    }
    setTimeout(check, 1000);
  };
  check();
}
