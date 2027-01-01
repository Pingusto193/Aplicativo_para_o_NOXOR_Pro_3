/**
 * Leitura por toque, como em ChartTouch.swift: tocar mostra um ponto por 4 segundos; segurar e arrastar percorre
 * o gráfico; deslizar continua rolando a página. Com o mouse, basta passar por cima.
 *
 * `inspect` recebe a posição em frações da largura e da altura, e `null` quando a leitura termina.
 */
export function touchable(node, inspect) {
  let release = 0;
  let hold = 0;
  let isHolding = false;
  let start = null;

  const show = (event) => {
    clearTimeout(release);
    const box = node.getBoundingClientRect();
    inspect({ x: (event.clientX - box.left) / box.width, y: (event.clientY - box.top) / box.height });
  };
  const releaseAfter = (milliseconds) => {
    clearTimeout(release);
    release = setTimeout(inspect, milliseconds, null);
  };
  const stopHolding = () => {
    clearTimeout(hold);
    start = null;
    if (!isHolding) return;
    isHolding = false;
    // O valor fica um instante na tela depois que o dedo sai.
    releaseAfter(1600);
  };

  node.classList.add('touchable');
  node.addEventListener('pointermove', (event) => {
    if (event.pointerType === 'mouse' || isHolding) show(event);
    else if (start && Math.hypot(event.clientX - start.x, event.clientY - start.y) > 10) clearTimeout(hold);
  });
  node.addEventListener('pointerdown', (event) => {
    if (event.pointerType === 'mouse') return;
    start = { x: event.clientX, y: event.clientY };
    hold = setTimeout(() => {
      isHolding = true;
      show(event);
    }, 250);
  });
  node.addEventListener('pointerleave', (event) => {
    if (event.pointerType === 'mouse') releaseAfter(150);
  });
  node.addEventListener('pointerup', stopHolding);
  node.addEventListener('pointercancel', stopHolding);
  node.addEventListener('click', (event) => {
    show(event);
    releaseAfter(4000);
  });
  // Com o dedo preso no gráfico, a página não rola nem abre o menu de seleção.
  node.addEventListener('touchmove', (event) => isHolding && event.preventDefault(), { passive: false });
  node.addEventListener('contextmenu', (event) => event.preventDefault());
  return node;
}
