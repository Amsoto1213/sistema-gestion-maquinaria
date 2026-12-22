import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { armarCambios, etiquetaCampo, textoValor, validarMotivo, valoresDe } from './correcciones';

describe('HU-23: corregir un reporte', () => {
  const control = { id: 'r1', estado: 'a_revisar', lectura_final: 1040, hubo_standby: false, horas_standby: null, recibo: null, observaciones: null };
  it('el formulario arranca con lo que trae el reporte', () => {
    expect(valoresDe('reportes_diarios', control)).toEqual({ lectura_final: '1040', hubo_standby: 'no', horas_standby: '', recibo: '', observaciones: '' });
  });
  it('solo manda lo que cambió', () => {
    const r = armarCambios('reportes_diarios', control, { lectura_final: '1030', hubo_standby: 'no', observaciones: '  ' });
    expect(r).toEqual({ ok: true, cambios: { lectura_final: 1030 } });
    expect(armarCambios('reportes_diarios', control, { lectura_final: '1040', hubo_standby: 'si', observaciones: 'Llovió' })).toEqual({
      ok: true,
      cambios: { hubo_standby: true, observaciones: 'Llovió' },
    });
  });
  it('las horas de standby piden que haya habido standby', () => {
    const v = valoresDe('reportes_diarios', control);
    expect(armarCambios('reportes_diarios', control, { ...v, horas_standby: '2,5' })).toMatchObject({ ok: false });
    expect(armarCambios('reportes_diarios', control, { ...v, hubo_standby: 'si', horas_standby: '2,5' })).toEqual({
      ok: true,
      cambios: { hubo_standby: true, horas_standby: 2.5 },
    });
  });
  it('acepta coma o punto decimal y rechaza lo que no es número', () => {
    const t = { id: 't1', estado: 'enviado', lectura: 1000, galones: 12, precio_galon: 15000, valor_cop: null, recibo: 'R-1' };
    const v = valoresDe('tanqueos', t);
    expect(armarCambios('tanqueos', t, { ...v, galones: '12,5' })).toEqual({ ok: true, cambios: { galones: 12.5 } });
    expect(armarCambios('tanqueos', t, { ...v, galones: '12.500' })).toEqual({ ok: true, cambios: { galones: 12.5 } });
    expect(armarCambios('tanqueos', t, { ...v, galones: 'doce' })).toEqual({ ok: false, error: 'Revise galones.' });
    expect(armarCambios('tanqueos', t, { ...v, precio_galon: '-1' })).toEqual({ ok: false, error: 'Revise precio del galón.' });
    expect(armarCambios('tanqueos', t, { ...v, precio_galon: '' })).toMatchObject({ ok: false });
    expect(armarCambios('tanqueos', t, { ...v, ciudad: ' Mahates ' })).toEqual({ ok: true, cambios: { ciudad: 'Mahates' } });
    expect(armarCambios('tanqueos', { ...t, ciudad: 'Mahates' }, { ...v, ciudad: '' })).toMatchObject({ ok: false });
  });
  it('quién pagó: sin marcar no es "por cobrar"', () => {
    const t = { id: 't1', estado: 'enviado', lectura: null, galones: 12, precio_galon: null, valor_cop: null, recibo: null, pagado_hyn: null };
    const v = valoresDe('tanqueos', t);
    expect(v.pagado_hyn).toBe('');
    expect(armarCambios('tanqueos', t, v)).toEqual({ ok: true, cambios: {} });
    expect(armarCambios('tanqueos', t, { ...v, pagado_hyn: 'no' })).toEqual({ ok: true, cambios: { pagado_hyn: false } });
    expect(armarCambios('tanqueos', { ...t, pagado_hyn: true }, v)).toEqual({ ok: true, cambios: { pagado_hyn: null } });
    expect(textoValor('pagado_hyn', null)).toBe('Sin marcar');
    expect(textoValor('pagado_hyn', false)).toBe('Por cobrar');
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
