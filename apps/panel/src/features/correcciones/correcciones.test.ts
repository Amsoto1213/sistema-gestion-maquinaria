import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { armarCambios, etiquetaCampo, textoValor, validarMotivo, valoresDe } from './correcciones';

describe('HU-23: corregir un reporte', () => {
  const control = { id: 'r1', estado: 'a_revisar', lectura_final: 1040, hubo_standby: false, observaciones: null };
  it('el formulario arranca con lo que trae el reporte', () => {
    expect(valoresDe('reportes_diarios', control)).toEqual({ lectura_final: '1040', hubo_standby: 'no', observaciones: '' });
  });
  it('solo manda lo que cambió', () => {
    const r = armarCambios('reportes_diarios', control, { lectura_final: '1030', hubo_standby: 'no', observaciones: '  ' });
    expect(r).toEqual({ ok: true, cambios: { lectura_final: 1030 } });
    expect(armarCambios('reportes_diarios', control, { lectura_final: '1040', hubo_standby: 'si', observaciones: 'Llovió' })).toEqual({
      ok: true,
      cambios: { hubo_standby: true, observaciones: 'Llovió' },
    });
  });
  it('acepta coma o punto decimal y rechaza lo que no es número', () => {
    const t = { id: 't1', estado: 'enviado', lectura: 1000, galones: 12, precio_galon: 15000, valor_cop: null, recibo: 'R-1' };
    const v = valoresDe('tanqueos', t);
    expect(armarCambios('tanqueos', t, { ...v, galones: '12,5' })).toEqual({ ok: true, cambios: { galones: 12.5 } });
    expect(armarCambios('tanqueos', t, { ...v, galones: '12.500' })).toEqual({ ok: true, cambios: { galones: 12.5 } });
    expect(armarCambios('tanqueos', t, { ...v, galones: 'doce' })).toEqual({ ok: false, error: 'Revise galones.' });
    expect(armarCambios('tanqueos', t, { ...v, precio_galon: '-1' })).toEqual({ ok: false, error: 'Revise precio del galón.' });
  });
  it('el motivo es obligatorio', () => {
    expect(validarMotivo('  ')).not.toBeNull();
    expect(validarMotivo('Confirmado por teléfono')).toBeNull();
  });
  it('el historial se lee en palabras', () => {
    expect(etiquetaCampo('reportes_diarios', 'lectura_final')).toBe('Lectura final');
    expect(etiquetaCampo('tanqueos', 'estado')).toBe('Estado');
    expect(textoValor('estado', 'anulado')).toBe('Anulado');
    expect(textoValor('hubo_standby', true)).toBe('Sí');
    expect(textoValor('observaciones', null)).toBe('vacío');
  });
});
