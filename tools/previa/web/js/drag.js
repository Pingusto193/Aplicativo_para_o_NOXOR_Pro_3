/** Com o mouse, arrastar rola como o dedo faria. Um arrasto não conta como clique. */
export function dragScroll(node, axis) {
  const side = axis === 'x' ? 'scrollLeft' : 'scrollTop';
  const place = (event) => (axis === 'x' ? event.clientX : event.clientY);
  let start = null;
  let hasMoved = false;

  node.addEventListener('pointerdown', (event) => {
    if (event.pointerType !== 'mouse' || event.button !== 0 || event.target.closest('input, select')) return;
    // O iPhone pode estar encolhido na página: a distância na tela vale mais do que a distância dentro dele.
    start = { pointer: place(event), scroll: node[side], scale: node.getBoundingClientRect().width / node.offsetWidth };
    hasMoved = false;
  });
  const drag = (event) => {
    if (!start) return;
    if (event.buttons === 0) {
      start = null;
      return;
    }
    const distance = place(event) - start.pointer;
    if (!hasMoved && Math.abs(distance) < 6) return;
    hasMoved = true;
    event.preventDefault();
    node.classList.add('is-dragging');
    node[side] = start.scroll - distance / start.scale;
  };
  const finish = () => {
    start = null;
    node.classList.remove('is-dragging');
  };
  window.addEventListener('pointermove', drag);
  window.addEventListener('pointerup', finish);
  node.addEventListener('click', (event) => {
    if (!hasMoved) return;
    hasMoved = false;
    event.stopPropagation();
    event.preventDefault();
  }, true);
  return node;
}
