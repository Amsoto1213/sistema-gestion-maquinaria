import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { filasExcel, formatear, hojasExcel, partirColumnas, inicioSemana, mover, semanaDe, totalesResumen, type Columna, type Resumen } from './resumenes';

describe('corte de la semana', () => {
  it('igual que inicio_semana() en SQL', () => {
    expect(inicioSemana('2026-12-17', 1)).toBe('2026-12-14'); // jueves → lunes 14
    expect(inicioSemana('2026-12-17', 4)).toBe('2026-12-17'); // corte jueves
    expect(inicioSemana('2026-12-16', 4)).toBe('2026-12-10'); // miércoles → jueves anterior
    expect(inicioSemana('2026-12-20', 1)).toBe('2026-12-14'); // domingo cierra la semana
  });
  it('calendario va de lunes a domingo y el día de corte se respeta', () => {
    expect(semanaDe('2026-12-17', { modo: 'calendario', diaInicio: 4 })).toEqual({ desde: '2026-12-14', hasta: '2026-12-20' });
    expect(semanaDe('2026-12-16', { modo: 'dia_inicio', diaInicio: 4 })).toEqual({ desde: '2026-12-10', hasta: '2026-12-16' });
  });
  it('cruza fin de año', () => {
    expect(semanaDe('2027-01-01', { modo: 'calendario', diaInicio: 1 })).toEqual({ desde: '2026-12-28', hasta: '2027-01-03' });
  });
});

describe('catálogo', () => {
  const r = (clave: string, orden: number): Resumen => ({ clave, nombre: clave, descripcion: null, columnas: [], activo: true, orden });
  it('mover sube y renumera', () => {
    expect(mover([r('a', 1), r('b', 2), r('c', 3)], 'c', -1).map((x) => `${x.clave}${x.orden}`)).toEqual(['a1', 'c2', 'b3']);
  });
  it('no se sale de la lista', () => {
    const l = [r('a', 1), r('b', 2)];
    expect(mover(l, 'a', -1)).toBe(l);
  });
});

describe('componente genérico', () => {
  const columnas: Columna[] = [
    { campo: 'equipo', titulo: 'Equipo', formato: 'texto' },
    { campo: 'galones', titulo: 'Galones', formato: 'decimal', total: true },
    { campo: 'variacion', titulo: 'Variación', formato: 'porcentaje' },
    { campo: 'costo', titulo: 'Costo', formato: 'pesos', total: true },
    { campo: 'pronto', titulo: 'Pronto', formato: 'alerta' },
  ];
  const filas = [
    { equipo: 'EXC-01', galones: 34.5, variacion: -0.125, costo: 350000, pronto: true },
    { equipo: 'EXC-02', galones: '10', variacion: null, costo: 100000, pronto: false },
  ];
  it('formatea según la columna', () => {
    expect(formatear(-0.125, 'porcentaje')).toBe('-12,5 %');
    expect(formatear(350000, 'pesos')).toBe('$350.000');
    expect(formatear(null, 'decimal')).toBe('—');
    expect(formatear(false, 'alerta')).toBe('');
  });
  it('los KPI suman las columnas marcadas', () => {
    expect(totalesResumen(columnas, filas).map((k) => [k.campo, k.valor])).toEqual([['galones', 44.5], ['costo', 450000]]);
  });
  it('el Excel deja los números como números', () => {
    expect(filasExcel(columnas, filas)[1]).toEqual(['EXC-02', 10, null, 100000, '']);
  });
});

describe('detalle por fila (R1: máquinas de cada obra)', () => {
  const columnas: Columna[] = [
    { campo: 'obra', titulo: 'Obra', formato: 'texto' },
    { campo: 'total', titulo: 'Total', formato: 'numero', total: true },
    {
      campo: 'maquinas',
      titulo: 'Máquinas',
      formato: 'detalle',
      columnas: [
        { campo: 'codigo', titulo: 'Equipo', formato: 'texto' },
        { campo: 'operador', titulo: 'Operador', formato: 'texto' },
      ],
    },
  ];
  const filas = [
    { obra: 'Turbaco', total: 2, maquinas: [{ codigo: 'EXC-01', operador: 'Fredy' }, { codigo: 'VH-01', operador: null }] },
    { obra: 'Mamonal', total: 0, maquinas: [] },
  ];
  it('la columna de detalle no va en la tabla ni en los totales', () => {
    const { visibles, detalle } = partirColumnas(columnas);
    expect(visibles.map((c) => c.campo)).toEqual(['obra', 'total']);
    expect(detalle?.campo).toBe('maquinas');
  });
  it('el Excel saca una hoja de máquinas con la obra al frente', () => {
    const [principal, sub] = hojasExcel('Flota por obra', columnas, filas);
    expect(principal.filas).toEqual([['Turbaco', 2], ['Mamonal', 0]]);
    expect(sub.nombre).toBe('Máquinas');
    expect(sub.columnas.map((c) => c.titulo)).toEqual(['Obra', 'Equipo', 'Operador']);
    expect(sub.filas).toEqual([['Turbaco', 'EXC-01', 'Fredy'], ['Turbaco', 'VH-01', null]]);
  });
  it('sin detalle, una sola hoja', () => {
    expect(hojasExcel('R4', columnas.slice(0, 2), filas)).toHaveLength(1);
  });
});
