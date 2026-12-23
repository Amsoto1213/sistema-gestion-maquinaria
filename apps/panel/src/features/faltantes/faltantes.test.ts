import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { armarControl, hoyColombia, restarDias, textoLecturas, textoTrabajado, type Contexto, type FormControl } from './faltantes';

const c: Contexto = { operador_id: 'o', obra_id: null, unidad: 'h', anterior: 1200, siguiente: { fecha: '2026-12-21', lectura_final: 1216.5 } };
const f: FormControl = { fecha: '2026-12-20', equipo: 'e', operador: 'o', obra: '', lectura: '1208,5', standby: 'no', actividad: '', recibo: ' ', observaciones: '' };

describe('controles que faltan', () => {
  it('dice entre qué lecturas cabe y cuánto trabajó', () => {
    expect(textoLecturas(c)).toBe('Entre 1.200 y 1.216,5');
    expect(textoLecturas({ ...c, siguiente: null })).toBe('Anterior: 1.200');
    expect(textoTrabajado('1208,5', c)).toBe('Trabajado: 8,5 h');
    expect(textoTrabajado('1100', c)).toBeNull();
  });
  it('arma el control y pide lo que falta', () => {
    expect(armarControl(f, 'x')).toEqual({
      ok: true,
      p: { client_id: 'x', fecha: '2026-12-20', equipo_id: 'e', operador_id: 'o', obra_id: null, lectura_final: 1208.5, hubo_standby: false, actividad_id: null, recibo: null, observaciones: null },
    });
    expect(armarControl({ ...f, operador: '' }, 'x')).toEqual({ ok: false, error: 'Escoja el operador.' });
    expect(armarControl({ ...f, lectura: '1.208,5' }, 'x').ok).toBe(false);
  });
  it('las fechas son las de Colombia', () => {
    expect(hoyColombia(new Date('2026-12-23T03:00:00Z'))).toBe('2026-12-22');
    expect(restarDias('2026-12-05', 15)).toBe('2026-11-20');
  });
});
