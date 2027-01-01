/** Recarrega a página quando um arquivo da prévia muda, e volta para onde a pessoa estava. Só no servidor local. */

const key = 'previa';

/** O que foi guardado antes de recarregar, uma vez só. */
export function savedState() {
  try {
    const text = sessionStorage.getItem(key);
    sessionStorage.removeItem(key);
    return JSON.parse(text) ?? {};
  } catch {
    return {};
  }
}

export function watchFiles(currentState) {
  if (!['localhost', '127.0.0.1'].includes(location.hostname)) return;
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
