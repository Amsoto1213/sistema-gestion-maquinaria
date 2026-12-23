import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { armarCambios, conValorTotal, etiquetaCampo, pidioCorreccion, textoValor, validarMotivo, valorAMano, valoresDe } from './correcciones';

describe('HU-23: corregir un reporte', () => {
  const control = { id: 'r1', estado: 'a_revisar', lectura_final: 1040, hubo_standby: false, recibo: null, observaciones: null };
  it('el formulario arranca con lo que trae el reporte', () => {
    expect(valoresDe('reportes_diarios', control)).toEqual({ lectura_final: '1040', hubo_standby: 'no', recibo: '', observaciones: '' });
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
  it('la administradora corrige todos los datos del tanqueo', () => {
    const t = { id: 't1', estado: 'enviado', equipo_id: 'e1', obra_id: 'o1', combustible: 'ACPM', galones: 10, precio_galon: 10000, ciudad: 'Mahates', valor_cop: 100000, entregado_a_nombre: 'Pedro' };
    const v = valoresDe('tanqueos', t);
    expect(armarCambios('tanqueos', t, v)).toEqual({ ok: true, cambios: {} });
    expect(armarCambios('tanqueos', t, { ...v, equipo_id: '', obra_id: 'o2', combustible: 'gasolina', entregado_a_nombre: 'Luis', valor_cop: '99000' })).toEqual({
      ok: true,
      cambios: { equipo_id: null, obra_id: 'o2', combustible: 'gasolina', entregado_a_nombre: 'Luis', valor_cop: 99000 },
    });
    expect(armarCambios('tanqueos', t, { ...v, galones: '' })).toMatchObject({ ok: false });
    expect(armarCambios('tanqueos', t, { ...v, entregado_a_nombre: '' })).toMatchObject({ ok: false });
  });
  it('el valor total sigue a galones × precio, salvo que lo hayan escrito a mano', () => {
    expect(valorAMano({ galones: 10, precio_galon: 10000, valor_cop: 100000 })).toBe(false);
    expect(valorAMano({ galones: 10, precio_galon: 10000, valor_cop: null })).toBe(false);
    expect(valorAMano({ galones: 10, precio_galon: 10000, valor_cop: 95000 })).toBe(true);
    expect(valorAMano({ galones: 10, precio_galon: null, valor_cop: 95000 })).toBe(true);
    expect(conValorTotal({ galones: '12,5', precio_galon: '10000', valor_cop: '100000' }).valor_cop).toBe('125000');
    expect(conValorTotal({ galones: '', precio_galon: '10000', valor_cop: '100000' }).valor_cop).toBe('100000');
  });
  it('HU-40: distingue el pedido de la persona de otros motivos de revisión', () => {
    expect(pidioCorreccion({ estado: 'a_revisar', motivo_revision: 'El operador pide corrección: era 1007' })).toBe(true);
    expect(pidioCorreccion({ estado: 'a_revisar', motivo_revision: 'Pide corrección: eran 7 m³' })).toBe(true);
    expect(pidioCorreccion({ estado: 'a_revisar', motivo_revision: 'lectura final menor que la anterior' })).toBe(false);
    expect(pidioCorreccion({ estado: 'enviado', motivo_revision: null })).toBe(false);
  });
  it('del preoperacional solo se corrige la lectura inicial', () => {
    const p = { id: 'p1', estado: 'a_revisar', lectura_inicial: 1000 };
    expect(armarCambios('preoperacionales', p, { lectura_inicial: '1001' })).toEqual({ ok: true, cambios: { lectura_inicial: 1001 } });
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
    expect(textoValor('equipo_id', 'e1', new Map([['e1', 'EXC-02']]))).toBe('EXC-02');
    expect(textoValor('equipo_id', null)).toBe('Bodega');
    expect(textoValor('obra_id', null)).toBe('Sin obra');
  });
});
