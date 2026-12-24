import { describe, expect, it } from 'vitest';
import { haceCuanto, textoDestino, textoReceptor, totalesPago } from './consulta';
import { filasTanqueosParaExcel } from './excel';

describe('tanqueos', () => {
  it('quien recibe: el nombre escrito o el operador registrado', () => {
    expect(textoReceptor({ entregado_a_nombre: null, receptor: { nombre: 'Fredy' } })).toBe('Fredy');
    expect(textoReceptor({ entregado_a_nombre: 'Pedro', receptor: null })).toBe('Pedro');
    expect(textoReceptor({ entregado_a_nombre: null, receptor: null })).toBe('—');
  });

  it('hace cuánto se pidió', () => {
    const ahora = new Date('2026-12-16T15:00:00Z');
    expect(haceCuanto('2026-12-16T14:59:50Z', ahora)).toBe('hace 1 min');
    expect(haceCuanto('2026-12-16T12:00:00Z', ahora)).toBe('hace 3 h');
    expect(haceCuanto('2026-12-15T14:00:00Z', ahora)).toBe('hace 1 día');
  });

  it('Excel: recibo, galones con tres decimales y precio del galón', () => {
    const [fila] = filasTanqueosParaExcel([
      {
        id: '1', client_id: 'c', equipo_id: 'e1', obra_id: 'o1', fecha: '2026-12-16', lectura: 1008.5, combustible: 'gasolina', galones: 55.147,
        precio_galon: 10880, ciudad: 'Cartagena', valor_cop: 600000, recibo: '140', numero: 1, pagado_hyn: true, datos_extra: {}, entregado_a_nombre: null, estado: 'enviado', motivo_revision: null,
        capturado_en: '2026-12-16T15:00:00Z', recibido_en: '2026-12-16T15:00:01Z',
        equipo: { id: 'e1', codigo: 'EXC-1', tipo: 'EXCAVADORA', placa: null, unidad: 'h' },
        obra: { nombre: 'Obra Prueba' }, despachador: { nombre: 'Encargado' }, receptor: { nombre: 'Fredy' }, hecho_por: null,
      },
    ]);
    expect(fila.slice(0, 14)).toEqual([
      '16/12/2026', '140', 'Obra Prueba', 'EXC-1', 'EXCAVADORA', '', 1008.5, 'h', 'Gasolina', 55.147, 10880, 600000,
      'Encargado', 'Fredy',
    ]);
    expect(fila.slice(-3)).toEqual(['H&N', 'Cartagena', '']);
  });

  it('sin máquina es Bodega', () => {
    expect(textoDestino({ equipo: null })).toBe('Bodega');
  });

  it('totales por quién pagó: sin anulados y con galones × precio si no hay valor', () => {
    const f = (pagado_hyn: boolean | null, galones: number, valor_cop: number | null, precio_galon: number | null = 10840, estado = 'enviado') =>
      ({ pagado_hyn, galones, valor_cop, precio_galon, estado }) as Parameters<typeof totalesPago>[0][number];
    const t = totalesPago([
      f(true, 25, 271000),
      f(true, 20, null),
      f(false, 10, 108400),
      f(null, 5, null, null),
      f(true, 99, 999999, 10840, 'anulado'),
    ]);
    expect(t.hyn).toEqual({ tanqueos: 2, galones: 45, valor: 487800, sinValor: 0 });
    expect(t.porCobrar).toEqual({ tanqueos: 1, galones: 10, valor: 108400, sinValor: 0 });
    expect(t.sinMarcar).toEqual({ tanqueos: 1, galones: 5, valor: 0, sinValor: 1 });
    expect(t.total).toEqual({ tanqueos: 4, galones: 60, valor: 596200, sinValor: 1 });
  });
});
