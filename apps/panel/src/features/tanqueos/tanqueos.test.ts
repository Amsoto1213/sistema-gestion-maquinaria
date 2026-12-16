import { describe, expect, it } from 'vitest';
import { haceCuanto, textoReceptor } from './consulta';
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

  it('Excel: números como números y gasolina con mayúscula', () => {
    const [fila] = filasTanqueosParaExcel([
      {
        id: '1', client_id: 'c', fecha: '2026-12-16', lectura: 1008.5, combustible: 'gasolina', galones: 35.5,
        valor_cop: 560000, entregado_a_nombre: null, estado: 'enviado', motivo_revision: null,
        capturado_en: '2026-12-16T15:00:00Z', recibido_en: '2026-12-16T15:00:01Z',
        equipo: { codigo: 'EXC-1', tipo: 'EXCAVADORA', placa: null, unidad: 'h' },
        obra: { nombre: 'Obra Prueba' }, despachador: { nombre: 'Encargado' }, receptor: { nombre: 'Fredy' },
      },
    ]);
    expect(fila.slice(0, 12)).toEqual([
      '16/12/2026', 'Obra Prueba', 'EXC-1', 'EXCAVADORA', '', 1008.5, 'h', 'Gasolina', 35.5, 560000, 'Encargado', 'Fredy',
    ]);
  });
});
