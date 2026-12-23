/** Lo que ya hace algo por su cuenta: un clic ahí no abre la fila. */
const CON_ACCION = 'a, button, input, select, textarea, label, [data-sin-clic]';

/**
 * ¿Este clic abre la fila? No, si cayó en un botón, enlace o casilla, ni si la
 * persona estaba seleccionando texto para copiarlo (un recibo, una placa).
 * El segundo clic de un doble clic no cuenta: volvería a cerrar lo que abrió el primero.
 */
export function clicAbre(destino: Pick<Element, 'closest'>, textoSeleccionado: string, veces = 1): boolean {
  return veces < 2 && textoSeleccionado === '' && destino.closest(CON_ACCION) === null;
}
