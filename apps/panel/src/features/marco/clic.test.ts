import { describe, expect, it } from 'vitest';
import { clicAbre } from './clic';

/** Elemento de mentira: `closest` encuentra solo la etiqueta que lo contiene. */
const dentroDe = (etiqueta: string | null) => ({
  closest: (selector: string) => (etiqueta && selector.split(', ').includes(etiqueta) ? ({} as Element) : null),
});

describe('clicAbre', () => {
  it('abre al tocar el texto de la fila', () => {
    expect(clicAbre(dentroDe(null), '')).toBe(true);
  });

  it.each(['a', 'button', 'input', 'select', 'label', '[data-sin-clic]'])('no abre al tocar %s', (etiqueta) => {
    expect(clicAbre(dentroDe(etiqueta), '')).toBe(false);
  });

  it('con doble clic queda abierta: el segundo clic no cuenta', () => {
    expect(clicAbre(dentroDe(null), '', 2)).toBe(false);
  });

  it('no abre mientras se selecciona texto para copiar', () => {
    expect(clicAbre(dentroDe(null), 'H-0012')).toBe(false);
  });
});
