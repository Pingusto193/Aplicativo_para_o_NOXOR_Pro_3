import { emptyMessage } from '../pieces.js';
import { screen } from '../stage.js';

/** Telas que dependem do Bluetooth ou do banco de dados do iPhone: a prévia só diz o que elas fazem. */
export const appOnly = (title, detail) => (options) => screen(
  { title, isLarge: false, ...options },
  emptyMessage({ symbol: 'phone', title: 'Só no aplicativo do iPhone', detail: `${detail} Esta tela não faz parte da prévia.` }));
