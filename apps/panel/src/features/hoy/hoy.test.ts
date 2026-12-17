import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { conteoEstados, equiposConProblema, haceCuanto, textoVence, type Tablero } from './hoy';

const ahora = new Date('2026-12-17T15:00:00Z');
const eq = (codigo: string, estado: Tablero['equipos'][number]['estado']) =>
  ({ id: codigo, codigo, tipo: 'Excavadora', estado, obra: 'Mahates', operador: null });

describe('tablero del día', () => {
  it('cuenta por estado con lo peor primero', () => {
    const c = conteoEstados([eq('EXC-01', 'operativo'), eq('EXC-02', 'no_apto'), eq('EXC-03', 'operativo')]);
    expect(c[0]).toEqual({ estado: 'no_apto', n: 1 });
    expect(c.at(-1)).toEqual({ estado: 'operativo', n: 2 });
  });
  it('lista solo los equipos que no están operativos', () => {
    expect(equiposConProblema([eq('EXC-01', 'operativo'), eq('EXC-02', 'varado')]).map((e) => e.codigo)).toEqual(['EXC-02']);
  });
  it('dice hace cuánto en palabras', () => {
    expect(haceCuanto('2026-12-17T14:35:00Z', ahora)).toBe('hace 25 min');
    expect(haceCuanto('2026-12-17T10:00:00Z', ahora)).toBe('hace 5 h');
    expect(haceCuanto('2026-12-16T12:00:00Z', ahora)).toBe('hace 1 día');
  });
  it('plazo de una novedad restringida', () => {
    expect(textoVence('2026-12-17T20:00:00Z', ahora)).toBe('vence en 5 h');
    expect(textoVence('2026-12-15T15:00:00Z', ahora)).toBe('vencida hace 2 días');
    expect(textoVence(null, ahora)).toBeNull();
  });
});
