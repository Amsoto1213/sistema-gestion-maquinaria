import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import {
  agrupar, diferenciaHora, filasExcelRendimiento, filtrosRendimiento, periodoPorDefecto, porcentaje, totales, urlReportes,
  COLUMNAS_EXCEL_RENDIMIENTO, marcaEstimado, medicion, type FilaRendimiento,
} from './rendimiento';

const fila = (x: Partial<FilaRendimiento>): FilaRendimiento => ({
  equipo_id: 'e1', codigo: 'EXC-01', tipo: 'EXCAVADORA', tipo_nombre: 'Excavadora', clase: 'mayor', unidad: 'h',
  obra: 'Mahates', horas: 17, dias_reportados: 2, dias_standby: 1, dias_novedad: 1, tanqueos: 2, galones: 34,
  galones_sin_costo: 0, costo_combustible: 350000, km: null, gal_hora: 2, km_gal: null, gal_dia: null,
  costo_hora: 20588, costo_km: null, tarifa_hora: 100000, valor_cobrado: 1700000, utilizacion: 0.315,
  viajes: 0, m3: 0, ciclo_min: null, a_revisar: 0, tramos: 1, ...x,
});

// 17-dic-2026, 3 a. m. en UTC = 16-dic en Colombia
const madrugada = new Date('2026-12-17T03:00:00Z');

describe('filtros de rendimiento', () => {
  it('por defecto, el mes en curso en hora de Colombia', () => {
    expect(periodoPorDefecto(madrugada)).toEqual({ desde: '2026-12-01', hasta: '2026-12-16' });
  });
  it('voltea un rango al revés y descarta lo inválido', () => {
    const f = filtrosRendimiento(new URLSearchParams('desde=2026-12-10&hasta=2026-12-01&obra=xx'), madrugada);
    expect(f).toEqual({ desde: '2026-12-01', hasta: '2026-12-10', obra: '' });
  });
});

describe('cálculos del panel', () => {
  it('diferencia = cobrado por hora menos costo de combustible por hora', () => {
    expect(diferenciaHora(fila({}))).toBe(79412);
    expect(diferenciaHora(fila({ tarifa_hora: null }))).toBeNull();
  });
  it('agrupa por unidad y suma totales', () => {
    const filas = [fila({}), fila({ equipo_id: 'v', unidad: 'km', horas: 0, valor_cobrado: null, viajes: 4, m3: 56 }),
                   fila({ equipo_id: 'r', unidad: 'ninguna', horas: 0, galones: 3, galones_sin_costo: 3, costo_combustible: 0, valor_cobrado: null })];
    const g = agrupar(filas);
    expect([g.horas.length, g.km.length, g.menores.length]).toEqual([1, 1, 1]);
    expect(totales(filas)).toMatchObject({ horas: 17, galones: 71, costo: 700000, sinCosto: 3, cobrado: 1700000, viajes: 4, m3: 56 });
  });
  it('porcentaje con una cifra decimal', () => {
    expect(porcentaje(0.315)).toBe('31,5 %');
    expect(porcentaje(null)).toBe('—');
  });
  it('el Excel trae una celda por columna y los números como números', () => {
    const [f] = filasExcelRendimiento([fila({})]);
    expect(f).toHaveLength(COLUMNAS_EXCEL_RENDIMIENTO.length);
    expect(f[4]).toBe(17);
    expect(f[19]).toBe(79412);
  });
});

describe('consumo de tanqueo a tanqueo', () => {
  it('sin tramos el consumo es estimado y se marca', () => {
    const f = fila({ tramos: 0 });
    expect(medicion(f)).toBe('Estimado');
    expect(marcaEstimado(f, f.gal_hora)).toBe('≈ ');
    expect(marcaEstimado(f, null)).toBe('');
  });
  it('con tramos es medido y no lleva marca', () => {
    expect(medicion(fila({}))).toBe('Tanqueo a tanqueo');
    expect(marcaEstimado(fila({}), 2)).toBe('');
  });
  it('sin galones o sin medidor no dice nada', () => {
    expect(medicion(fila({ galones: 0 }))).toBe('');
    expect(medicion(fila({ unidad: 'ninguna' }))).toBe('');
  });
});

describe('del rendimiento a los reportes', () => {
  const filtros = { desde: '2026-12-01', hasta: '2026-12-16', obra: '' };

  it('lleva el equipo y las mismas fechas, con el tipo de reporte que corresponde', () => {
    const url = (f: Partial<FilaRendimiento>) => urlReportes({ ...fila(f), equipo_id: 'eq' }, filtros);
    expect(url({ unidad: 'h', viajes: 0 })).toBe('/reportes?equipo=eq&desde=2026-12-01&hasta=2026-12-16');
    expect(url({ unidad: 'km', viajes: 3 })).toContain('tipo=viajes&equipo=eq');
    expect(url({ unidad: 'ninguna', viajes: 0 })).toContain('tipo=tanqueos&equipo=eq');
  });
});
