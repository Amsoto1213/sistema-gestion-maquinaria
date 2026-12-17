import { describe, expect, it } from 'vitest';
import { esOscuro, leerPreferencia } from './tema';

// vite.config.ts (test.css) deja pasar este archivo; si no, vitest lo entrega vacío.
import css from './tema-oscuro.css?raw';

describe('leerPreferencia', () => {
  it('acepta claro y oscuro; cualquier otra cosa es automático', () => {
    expect(leerPreferencia('claro')).toBe('claro');
    expect(leerPreferencia('oscuro')).toBe('oscuro');
    expect(leerPreferencia(null)).toBe('sistema');
    expect(leerPreferencia('dark')).toBe('sistema');
  });
});

describe('esOscuro', () => {
  it('la elección de la persona manda sobre el computador', () => {
    expect(esOscuro('oscuro', false)).toBe(true);
    expect(esOscuro('claro', true)).toBe(false);
  });
  it('en automático sigue al computador', () => {
    expect(esOscuro('sistema', true)).toBe(true);
    expect(esOscuro('sistema', false)).toBe(false);
  });
});

// Toda clase de color que use el panel debe tener su versión oscura en
// tema-oscuro.css, o estar en su lista "sin-cambio". Así una pantalla nueva no
// queda con fondo blanco o texto ilegible en modo oscuro sin que nadie lo note.
describe('cobertura del modo oscuro', () => {
  const fuentes = import.meta.glob<string>('/src/**/*.{ts,tsx}', {
    query: '?raw',
    import: 'default',
    eager: true,
  });
  const color = /(?<![\w-])((?:hover:)?(?:bg|text|border)-(?:white|black|[a-z]+-\d{2,3}))(?![\w-])/g;
  const usadas = new Set<string>();
  for (const [ruta, texto] of Object.entries(fuentes)) {
    if (ruta.endsWith('.test.ts') || ruta.endsWith('database.types.ts')) continue;
    for (const m of texto.matchAll(color)) usadas.add(m[1]);
  }
  const sinCambio = new Set((css.match(/sin-cambio:([^*]*)\*\//)?.[1] ?? '').split(/\s+/).filter(Boolean));
  const cubiertas = new Set([...css.matchAll(/\.((?:hover\\:)?(?:bg|text|border)-[a-z]+(?:-\d{2,3})?)/g)].map((m) => m[1].replace('\\:', ':')));

  it('lee el css', () => { expect(css.length).toBeGreaterThan(1000); });
  it('encuentra clases de color en el código', () => {
    expect(usadas.size).toBeGreaterThan(20);
  });

  it('cada clase de color tiene versión oscura o está marcada sin cambio', () => {
    const faltan = [...usadas].filter((c) => !cubiertas.has(c) && !sinCambio.has(c)).sort();
    expect(faltan).toEqual([]);
  });
});
