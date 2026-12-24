import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import {
  armarCuenta, claveDe, hojasCuenta, leerCantidad, leerPesos, marcadoDe, marcadosAlAbrir, sugerirCliente, totalBorrador,
  type Borrador, type Cuenta, type Pendiente, type PorCobrar, type ReportePendiente,
} from './cobros';

const rep = (id: string, cantidad: number, mas: Partial<ReportePendiente> = {}): ReportePendiente =>
  ({ id, fecha: '2026-12-02', recibo: null, numero: 1, cantidad, a_revisar: false, cuentas: [], ...mas });
const horas: Pendiente = {
  tipo: 'horas', equipo_id: 'e1', codigo: 'EXC-01', equipo: 'EXCAVADORA', origen: null, destino: null,
  cantidad: 14.5, valor_unitario: 150000, reportes: 3, standby: 1, a_revisar: 0, ids: ['a', 'b', 'c'],
  detalle: [rep('a', 0), rep('b', 8.5), rep('c', 6)],
};
const viajes: Pendiente = {
  tipo: 'viajes', equipo_id: 'e2', codigo: 'VOL-02', equipo: 'VOLQUETA', origen: 'ARROYO HONDO', destino: 'MAHATES',
  cantidad: 2, valor_unitario: null, reportes: 2, standby: 0, a_revisar: 0, ids: ['d', 'e'], detalle: [rep('d', 1), rep('e', 1)],
};
const tanqueos: Pendiente = {
  tipo: 'combustible', equipo_id: 'e1', codigo: 'EXC-01', equipo: 'EXCAVADORA', origen: null, destino: null,
  cantidad: 35.3, valor_unitario: null, reportes: 3, standby: 0, a_revisar: 0, ids: ['t1', 't2', 't3'],
  detalle: [rep('t1', 10.1, { valor: 101000 }), rep('t2', 20.2, { valor: 222200 }), rep('t3', 5, { valor: null })],
};
const combustible = { tanqueos: 4, galones: 221.4, valor: 2399976, pagado_hyn: 0, sin_marcar: 4 };
const p: PorCobrar = { renglones: [horas, viajes], tanqueos: [tanqueos], en_otras_cuentas: [], sin_horas: 0, combustible, siguiente: 1, primera: true, contratista: 'Consorcio' };
const b: Borrador = { cobrar_a: 'Consorcio', nit: '', notas: '', numero: '41', valores: {}, marcados: marcadosAlAbrir(p), otros: [] };
const soloHoras = new Set(['a', 'b', 'c']);
const f = { desde: '2026-12-01', hasta: '2026-12-21', obra: 'o', equipo: '' };

describe('HU-36: armar la cuenta', () => {
  it('lee pesos y cantidades como se escriben en Colombia', () => {
    expect([leerPesos('150.000'), leerPesos('$ 1.250.000'), leerPesos('90000')]).toEqual([150000, 1250000, 90000]);
    expect([leerPesos('150,5'), leerPesos('1.50'), leerPesos(''), leerPesos('-3')]).toEqual([null, null, null, null]);
    expect([leerCantidad('1,5'), leerCantidad('0'), leerCantidad('x')]).toEqual([1.5, null, null]);
  });

  it('no deja cerrar con un recorrido sin valor, pero sí si se quita', () => {
    expect(armarCuenta('id', f, p, b)).toMatchObject({ ok: false });
    const r = armarCuenta('id', f, p, { ...b, marcados: soloHoras });
    expect(r).toMatchObject({ ok: true, cuenta: { id: 'id', numero: 41, renglones: [{ tipo: 'horas', valor_unitario: 150000, ids: ['a', 'b', 'c'] }] } });
  });

  it('suma horas, viajes y renglones agregados; los tanqueos no entran si no se marcan', () => {
    const completo = { ...b, valores: { [claveDe(viajes)]: '250.000' }, otros: [{ clave: 'x', descripcion: 'Standby', cantidad: '2', valor: '300.000' }] };
    expect(totalBorrador([horas, viajes, tanqueos], completo)).toBe(2175000 + 500000 + 600000);
    const r = armarCuenta('id', f, p, completo);
    expect(r.ok && r.cuenta.renglones.map((x) => x.tipo)).toEqual(['horas', 'viajes', 'otro']);
  });

  it('se cobra solo lo marcado, uno por uno, y cada tanqueo por su valor', () => {
    const algunos = { ...b, marcados: new Set(['b', 't1', 't2']) };
    expect(marcadoDe(tanqueos, algunos)).toMatchObject({ cantidad: 30.3, valor: 323200 });
    expect(totalBorrador([horas, viajes, tanqueos], algunos)).toBe(8.5 * 150000 + 323200);
    expect(armarCuenta('id', f, p, algunos)).toMatchObject({ ok: true, cuenta: { renglones: [
      { tipo: 'horas', cantidad: 8.5, ids: ['b'] },
      { tipo: 'combustible', equipo_id: 'e1', cantidad: 30.3, valor: 323200, ids: ['t1', 't2'] },
    ] } });
    expect(armarCuenta('id', f, p, { ...b, marcados: new Set() })).toMatchObject({ ok: false });
  });

  it('el número solo se manda en la primera cuenta', () => {
    const r = armarCuenta('id', f, { ...p, primera: false }, { ...b, marcados: soloHoras, numero: '' });
    expect(r.ok && 'numero' in r.cuenta).toBe(false);
    expect(armarCuenta('id', f, p, { ...b, marcados: soloHoras, numero: 'A1' })).toMatchObject({ ok: false });
  });
});

describe('HU-36: la cuenta guardada', () => {
  const cuenta = {
    id: 'x', numero: 41, cobrar_a: 'Consorcio Vial', nit: '900', notas: null, desde: '2026-12-01', hasta: '2026-12-21',
    total: 2175000, creada_en: '2026-12-22T15:00:00Z', anulada_en: null, motivo_anulacion: null, obra_id: 'o', equipo_id: null,
    obra: { nombre: 'Mahates' }, equipo: null, combustible,
    renglones: [{ tipo: 'horas', descripcion: 'Horas de EXCAVADORA EXC-01', cantidad: 14.5, unidad: 'h', valor_unitario: 150000, valor: 2175000,
      detalle: [{ fecha: '2026-12-02', recibo: '10', cantidad: 14.5, inicial: 100, final: 114.5, standby: true }] }],
  } as Cuenta;

  it('trae total, combustible informativo y el detalle por recibo, con una celda por columna', () => {
    const hojas = hojasCuenta(cuenta);
    expect(hojas.map((h) => h.nombre)).toEqual(['Cuenta', 'Detalle']);
    expect(hojas[0].bloques[0].totales).toEqual([['Total a pagar', null, '', null, 2175000]]);
    expect(hojas[0].bloques[1].titulo).toContain('informativo');
    for (const bl of hojas.flatMap((h) => h.bloques))
      for (const x of [...bl.filas, ...(bl.totales ?? [])]) expect(x).toHaveLength(bl.columnas.length);
  });

  it('con combustible cobrado, el detalle trae cada tanqueo y el informativo lo aclara', () => {
    const hojas = hojasCuenta({ ...cuenta, renglones: [{ tipo: 'combustible', descripcion: 'Combustible de EXCAVADORA EXC-01', cantidad: 30.3, unidad: 'gal', valor_unitario: null, valor: 323200,
      detalle: [{ fecha: '2026-12-02', recibo: null, numero: 7, cantidad: 10.1, combustible: 'ACPM', precio: 10000, valor: 101000 }] }] });
    expect(hojas[0].bloques[1].titulo).toContain('lo que se cobra está arriba');
    expect(hojas[1].bloques[0].filas).toEqual([['02/12/2026', 'T-0007', 'ACPM', 10.1, 10000, 101000]]);
    for (const bl of hojas.flatMap((h) => h.bloques))
      for (const x of [...bl.filas, ...(bl.totales ?? [])]) expect(x).toHaveLength(bl.columnas.length);
  });

  it('propone el cliente de la última cuenta de la obra o el contratista', () => {
    expect(sugerirCliente([cuenta], f, 'Otro')).toEqual({ cobrar_a: 'Consorcio Vial', nit: '900' });
    expect(sugerirCliente([cuenta], { ...f, obra: 'z' }, 'Otro')).toEqual({ cobrar_a: 'Otro', nit: '' });
  });
});
