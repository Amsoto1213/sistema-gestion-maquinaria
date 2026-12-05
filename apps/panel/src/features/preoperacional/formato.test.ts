import { describe, expect, it } from 'vitest';
import { horaLocalAIso, itemsMalos, ordenarParaVobo, textoItemsMalos } from './formato';
import { filasParaExcelPreop } from './excel';
import type { PreoperacionalFila } from './consulta';

const base = {
  id: 'x',
  fecha: '2026-12-07',
  concepto: 'APTO',
  lectura_inicial: 1000,
  lectura_esperada: 1000,
  lectura_corregida: false,
  licencia_numero: 'L-1',
  licencia_vence: null,
  estado: 'enviado',
  motivo_revision: null,
  vobo_en: null,
  autorizado_en: null,
  capturado_en: '2026-12-07T11:00:00Z',
  recibido_en: '2026-12-07T11:05:00Z',
  equipo: { codigo: 'EXC-1', tipo: 'EXC', marca: null, linea: null, unidad: 'h' },
  obra: { nombre: 'Obra Prueba' },
  operador: { nombre: 'Fredy', usuario: 'fredy' },
  plantilla: { codigo_formato: 'FT-SST-001-EX' },
  items: [],
} as unknown as PreoperacionalFila;

describe('ítems en M', () => {
  it('ordena por número y marca los críticos', () => {
    const p = {
      ...base,
      items: [
        { calificacion: 'M', observacion: 'fundida', item: { numero: 7, texto: 'Luces', critico: false } },
        { calificacion: 'M', observacion: null, item: { numero: 2, texto: 'Frenos', critico: true } },
      ],
    } as unknown as PreoperacionalFila;
    expect(itemsMalos(p).map((i) => i.numero)).toEqual([2, 7]);
    expect(textoItemsMalos(itemsMalos(p))).toBe('2. Frenos (CRÍTICO) · 7. Luces: fundida');
  });
});

describe('ordenarParaVobo', () => {
  it('pendientes primero; entre ellos NO APTO, RESTR. y luego APTO', () => {
    const filas = [
      { id: 'apto', vobo_en: null, concepto: 'APTO', fecha: '2026-12-07', capturado_en: 'b' },
      { id: 'hecho', vobo_en: '2026-12-07T12:00:00Z', concepto: 'NO_APTO', fecha: '2026-12-07', capturado_en: 'c' },
      { id: 'restr', vobo_en: null, concepto: 'RESTR', fecha: '2026-12-06', capturado_en: 'a' },
      { id: 'no', vobo_en: null, concepto: 'NO_APTO', fecha: '2026-12-05', capturado_en: 'a' },
    ];
    expect(ordenarParaVobo(filas).map((f) => f.id)).toEqual(['no', 'restr', 'apto', 'hecho']);
  });
});

describe('Excel del preoperacional', () => {
  it('una fila por preoperacional, con concepto legible y Vo.Bo. pendiente', () => {
    const [fila] = filasParaExcelPreop([{ ...base, concepto: 'RESTR' } as PreoperacionalFila]);
    expect(fila[0]).toBe('07/12/2026');
    expect(fila[4]).toBe('FT-SST-001-EX');
    expect(fila[8]).toBe(1000);
    expect(fila[10]).toBe('RESTR.');
    expect(fila[14]).toBe('Pendiente');
  });
});

describe('horaLocalAIso', () => {
  it('la hora del input es de Colombia', () => {
    expect(horaLocalAIso('2026-12-07T08:30')).toBe('2026-12-07T08:30:00-05:00');
    expect(horaLocalAIso('')).toBeUndefined();
  });
});
