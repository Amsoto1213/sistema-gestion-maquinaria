import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { armar, BODEGA, leer, notaDe, OTRO, paraOtro, propuestos, vacios, visibles, type Contexto, type Valores } from './crear';

const c: Contexto = {
  obra_id: 'o', conductor_id: 'p', recibe: 'Ana', despachador_id: null, unidad: 'km', lectura_antes: 5000, lectura_despues: null, viajes_dia: 2, tanqueos_dia: 0,
};
const viaje: Valores = { ...vacios('viaje'), fecha: '2026-12-20', equipo: 'v', persona: 'p', obra: 'o', material: '3', m3: '7,5', recibe: 'Pedro' };
const tanqueo: Valores = {
  ...vacios('tanqueo'), fecha: '2026-12-20', equipo: 'e', obra: 'o', persona: 'p', recibe: 'Ana', galones: '12,5', precio: '10.840', ciudad: 'Mahates', lectura: '5010',
};
const error = (r: ReturnType<typeof armar>) => (r.ok ? null : r.error);

describe('crear un viaje', () => {
  it('lo arma y pide lo que falta', () => {
    const r = armar('viaje', { ...viaje, hora_cargue: '08:00' }, 'x');
    expect(r.ok && r.p).toMatchObject({ client_id: 'x', conductor_id: 'p', material_id: 3, material_otro: null, m3: 7.5, hora_cargue: '08:00', hora_descargue: null, recibo: null });
    expect(error(armar('viaje', { ...viaje, material: OTRO }, 'x'))).toBe('Escriba qué material.');
    expect(error(armar('viaje', { ...viaje, m3: '75' }, 'x'))).toMatch(/75 es mucho/);
    expect(error(armar('viaje', { ...viaje, hora_cargue: '10:00', hora_descargue: '09:00' }, 'x'))).toMatch(/antes del cargue/);
    expect(error(armar('viaje', { ...viaje, recibe: ' ' }, 'x'))).toBe('Escriba quién recibió.');
  });
  it('el siguiente conserva la volqueta y borra la remisión y las horas', () => {
    const v = paraOtro('viaje', { ...viaje, recibo: '20', hora_cargue: '08:00' });
    expect(v).toMatchObject({ equipo: 'v', m3: '7,5', recibo: '', hora_cargue: '' });
  });
});

describe('crear un tanqueo', () => {
  it('lo arma, con el precio como lo escriben en pesos', () => {
    const r = armar('tanqueo', tanqueo, 'x');
    expect(r.ok && r.p).toMatchObject({ equipo_id: 'e', despachado_por: 'p', galones: 12.5, precio_galon: 10840, valor_cop: null, lectura: 5010, hora: null, pagado_hyn: null });
    const b = armar('tanqueo', { ...tanqueo, equipo: BODEGA, pago: 'por_cobrar' }, 'x');
    expect(b.ok && b.p).toMatchObject({ equipo_id: null, lectura: null, pagado_hyn: false });
    expect(error(armar('tanqueo', { ...tanqueo, precio: '' }, 'x'))).toMatch(/precio del galón/);
    expect(error(armar('tanqueo', { ...tanqueo, valor: 'mil' }, 'x'))).toMatch(/valor total/);
    expect(error(armar('tanqueo', { ...tanqueo, ciudad: '' }, 'x'))).toMatch(/ciudad/);
  });
  it('en Bodega no se pide lectura', () => {
    expect(visibles('tanqueo', { ...tanqueo, equipo: BODEGA }).some((x) => x.k === 'lectura')).toBe(false);
  });
});

describe('lo que propone y avisa', () => {
  it('propone la obra y la persona, y avisa si ya hay viajes ese día', () => {
    expect(propuestos('viaje', c)).toEqual({ obra: 'o', persona: 'p' });
    expect(propuestos('tanqueo', c)).toEqual({ obra: 'o', persona: '', recibe: 'Ana' });
    expect(notaDe('viaje', 'equipo', viaje, c)).toBe('Ya tiene 2 viajes ese día');
    expect(notaDe('tanqueo', 'equipo', tanqueo, c)).toBeNull();
    expect(notaDe('tanqueo', 'lectura', tanqueo, c)).toBe('Anterior: 5.000');
    expect(notaDe('tanqueo', 'valor', tanqueo, c)).toBe('$135.500 (galones × precio)');
  });
  it('lee números con coma, y el punto de miles solo en pesos', () => {
    expect([leer('12,5'), leer('12.5'), leer('$ 1.250.000', true), leer('10840.5', true)]).toEqual([12.5, 12.5, 1250000, 10840.5]);
    expect(leer('5.010.200')).toBeNaN();
  });
});
