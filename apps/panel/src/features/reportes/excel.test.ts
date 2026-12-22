import { describe, expect, it, vi } from 'vitest';

// consulta.ts crea el cliente de Supabase al importarse; aquí no hace falta.
vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import type { ReporteDiarioFila } from './consulta';
import { COLUMNAS_EXCEL, filasParaExcel } from './excel';

const base: ReporteDiarioFila = {
  id: 'r-1',
  fecha: '2026-11-03',
  lectura_inicial: 1000,
  lectura_final: 1008.5,
  trabajado: 8.5,
  hubo_standby: true,
  novedades: ['pinchado', 'otro'],
  novedad_otro: 'Manguera suelta',
  observaciones: null,
  estado: 'a_revisar',
  motivo_revision: 'Segundo reporte del día',
  firmado_en: null,
  capturado_en: '2026-11-03T15:00:00Z',
  recibido_en: '2026-11-03T15:05:00Z',
  actividad_otra: null,
  recibo: '3094',
  datos_extra: {},
  actividad: { nombre: 'Excavación' },
  equipo: { id: 'e1', codigo: 'EXC-1', tipo: 'Excavadora', marca: 'HITACHI', linea: 'ZX210', unidad: 'h', tarifa: { tarifa_hora: 140000 } },
  obra: { nombre: 'Obra Prueba', responsable: 'Ing. Pérez', contratista: 'UT SLG 23' },
  operador: { nombre: 'Fredy', usuario: 'fredy' },
};

describe('filasParaExcel', () => {
  it('una fila con tantas celdas como columnas', () => {
    const [fila] = filasParaExcel([base]);
    expect(fila).toHaveLength(COLUMNAS_EXCEL.length);
  });

  it('convierte cada dato a lo que lee la administradora', () => {
    const [fila] = filasParaExcel([base]);
    const celda = (titulo: string) => fila[COLUMNAS_EXCEL.findIndex((c) => c.titulo === titulo)];

    expect(celda('Fecha')).toBe('03/11/2026');
    expect(celda('Equipo')).toBe('EXC-1');
    expect(celda('Operador')).toBe('Fredy');
    expect(celda('Lectura final')).toBe(1008.5);
    expect(celda('Trabajado')).toBe(8.5);
    expect(celda('Standby')).toBe('Sí');
    expect(celda('Novedades')).toBe('Pinchado, Otro: Manguera suelta');
    expect(celda('Actividad')).toBe('Excavación');
    expect(celda('Ingeniero / responsable')).toBe('Ing. Pérez');
    expect(celda('Contratista')).toBe('UT SLG 23');
    expect(celda('Tarifa hora')).toBe(140000);
    expect(celda('Valor horas')).toBe(1190000);
    expect(celda('Recibo')).toBe('3094');
    expect(celda('Estado')).toBe('A revisar');
    expect(celda('Firmado')).toBe('Pendiente');
    // 15:05 UTC = 10:05 en Colombia
    expect(String(celda('Recibido'))).toContain('10:05');
  });

  it('lluvia y sin acceso se leen en español; sin tarifa no hay valor', () => {
    const [fila] = filasParaExcel([
      { ...base, novedades: ['lluvia', 'sin_acceso', 'sin_frente'], actividad: null, actividad_otra: 'Riego', equipo: { ...base.equipo!, tarifa: null } },
    ]);
    const celda = (titulo: string) => fila[COLUMNAS_EXCEL.findIndex((c) => c.titulo === titulo)];
    expect(celda('Novedades')).toBe('Lluvia, Sin acceso, Sin frente de trabajo');
    expect(celda('Actividad')).toBe('Otra: Riego');
    expect(celda('Valor horas')).toBeNull();
  });

  it('sin lectura inicial (primer reporte del equipo) deja la celda vacía', () => {
    const [fila] = filasParaExcel([{ ...base, lectura_inicial: null, trabajado: null }]);
    const i = COLUMNAS_EXCEL.findIndex((c) => c.titulo === 'Lectura inicial');
    expect(fila[i]).toBeNull();
    expect(fila[i + 2]).toBeNull();
  });
});
