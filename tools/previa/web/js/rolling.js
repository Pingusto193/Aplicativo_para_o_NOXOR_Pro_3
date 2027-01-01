import { el } from './dom.js';

/**
 * Número que gira até o valor quando o bloco entra na tela, e de um valor para o outro quando muda. Cada
 * algarismo é uma roda de 0 a 9; o leitor de tela recebe o texto inteiro.
 */
export function rolling(text, className = '') {
  const spoken = el('span', { class: 'spoken' });
  const wheels = el('span', { class: 'wheels', 'aria-hidden': 'true' });
  const node = el('span', { class: `rolling ${className}` }, spoken, wheels);
  let shape = null;

  node.setText = (next) => {
    spoken.textContent = next;
    const nextShape = next.replace(/\d/g, '0');
    if (nextShape !== shape) {
      shape = nextShape;
      wheels.replaceChildren(...[...next].map(piece));
    }
    // Quem está lendo um gráfico com o dedo não espera o número assentar devagar.
    node.classList.toggle('is-live', node.isConnected);
    const digits = next.replace(/\D/g, '');
    wheels.querySelectorAll('.wheel').forEach((wheel, index) => wheel.style.setProperty('--digit', digits[index]));
  };
  node.setText(text);
  return node;
}

const turns = '0123456789'.split('');

function piece(character) {
  if (!/\d/.test(character)) return document.createTextNode(character);
  return el(
    'span', { class: 'wheel' }, el('span', { class: 'reel' }, turns.map((digit) => el('span', {}, digit))));
}
