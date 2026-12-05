import { describe, expect, it } from 'vitest';
import { ordenarAlertas } from './alertas';

describe('ordenarAlertas', () => {
  it('NO APTO primero, luego vencidas y RESTR.; dentro de cada una, la más reciente', () => {
    const r = ordenarAlertas([
      { id: 1, tipo: 'restringido', creada_en: '2026-12-07T10:00:00Z' },
      { id: 2, tipo: 'no_apto', creada_en: '2026-12-06T10:00:00Z' },
      { id: 3, tipo: 'novedad_vencida', creada_en: '2026-12-07T09:00:00Z' },
      { id: 4, tipo: 'no_apto', creada_en: '2026-12-07T08:00:00Z' },
    ]);
    expect(r.map((a) => a.id)).toEqual([4, 2, 3, 1]);
  });
});
