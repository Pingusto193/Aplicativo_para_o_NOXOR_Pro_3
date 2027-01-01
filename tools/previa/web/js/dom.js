const SVG = 'http://www.w3.org/2000/svg';

/** Cria um elemento. Textos entram como texto, nunca como HTML. */
export function el(tag, options = {}, ...children) {
  return fill(document.createElement(tag), options, children);
}

/** O mesmo para as peças de um desenho. */
export function svg(tag, options = {}, ...children) {
  return fill(document.createElementNS(SVG, tag), options, children);
}

function fill(node, options, children) {
  for (const [name, value] of Object.entries(options)) {
    if (value === undefined || value === null) continue;
    // Nos atributos de acessibilidade, "falso" também é uma resposta.
    if (name.startsWith('aria-')) {
      node.setAttribute(name, value);
      continue;
    }
    if (value === false) continue;
    if (name === 'style') {
      for (const [property, setting] of Object.entries(value)) node.style.setProperty(property, setting);
    } else if (name.startsWith('on')) {
      node.addEventListener(name.slice(2), value);
    } else {
      node.setAttribute(name, value === true ? '' : value);
    }
  }
  node.append(...present(children));
  return node;
}

/** Tira o que não existe: uma parte opcional da tela pode ser `null` ou `false`. */
export function present(children) {
  return children.flat(Infinity).filter((child) => child !== undefined && child !== null && child !== false);
}

/** Muda atributos de um desenho de uma vez. */
export function set(node, attributes) {
  for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
  return node;
}

export const pause = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
