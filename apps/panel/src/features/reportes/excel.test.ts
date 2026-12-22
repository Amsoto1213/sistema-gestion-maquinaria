import { describe, expect, it, vi } from 'vitest';

// consulta.ts crea el cliente de Supabase al importarse; aquí no hace falta.
vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import type { ReporteDiarioFila } from './consulta';
import { COLUMNAS_EXCEL, filasParaExcel } from './excel';
import { faltaFirmaObra, textoRecibo, textoStandby } from './formato';

const base: ReporteDiarioFila = {
  id: 'r-1',
  client_id: 'c-1',
  fecha: '2026-11-03',
  lectura_inicial: 1000,
  lectura_final: 1008.5,
  trabajado: 8.5,
  hubo_standby: true,
  horas_standby: 2.5,
  numero: 12,
  novedades: ['pinchado', 'otro'],
  novedad_otro: 'Manguera suelta',
  observaciones: null,
  estado: 'a_revisar',
  motivo_revision: 'Segundo reporte del día',
  firmado_en: '2026-11-04T15:00:00Z', // la de la administradora ya no cuenta
  representante_nombre: null,
  representante_cedula: null,
  representante_firmado_en: null,
  capturado_en: '2026-11-03T15:00:00Z',
  recibido_en: '2026-11-03T15:05:00Z',
  actividad_otra: null,
  recibo: '3094',
  datos_extra: {},
  cuenta_id: null,
  actividad: { nombre: 'Excavación' },
  equipo: { id: 'e1', codigo: 'EXC-1', tipo: 'Excavadora', marca: 'HITACHI', linea: 'ZX210', placa: null, serie: 'S-1', unidad: 'h', tarifa: { tarifa_hora: 140000 } },
  obra: { nombre: 'Obra Prueba', direccion: null, responsable: 'Ing. Pérez', contratista: 'UT SLG 23' },
  operador: { nombre: 'Fredy', usuario: 'fredy', cedula: null },
};

describe('número propio y standby (HU-38)', () => {
  it('manda el recibo en papel; si no hay, el número del servidor', () => {
    expect(textoRecibo('control', base)).toBe('3094');
    expect(textoRecibo('control', { ...base, recibo: null })).toBe('H-0012');
    expect(textoRecibo('viaje', { recibo: '', numero: 12345 })).toBe('V-12345');
    // Una cuenta guardada antes de la HU-38 no trae número.
    expect(textoRecibo('viaje', { recibo: null })).toBe('—');
  });
  it('las horas solo si las escribieron', () => {
    expect(textoStandby(base)).toBe('Sí (2,5 h)');
    expect(textoStandby({ hubo_standby: true, horas_standby: null })).toBe('Sí');
    expect(textoStandby({ hubo_standby: false, horas_standby: null })).toBe('No');
  });
});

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
    expect(celda('Horas de standby')).toBe(2.5);
    expect(celda('Estado')).toBe('A revisar');
    expect(celda('Firmó por la obra')).toBe('Sin firma');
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

  it('dice quién firmó por la obra y cuándo', () => {
    const [fila] = filasParaExcel([
      { ...base, representante_nombre: 'Ing. Mejía', representante_cedula: '123', representante_firmado_en: '2026-11-03T21:30:00Z' },
    ]);
    const celda = (titulo: string) => fila[COLUMNAS_EXCEL.findIndex((c) => c.titulo === titulo)];
    expect(celda('Firmó por la obra')).toBe('Ing. Mejía');
    expect(celda('Cédula')).toBe('123');
    expect(String(celda('Fecha de firma'))).toContain('4:30');
  });

  it('un reporte anulado no espera firma', () => {
    expect(faltaFirmaObra(base)).toBe(true);
    expect(faltaFirmaObra({ ...base, estado: 'anulado' })).toBe(false);
  });

  it('sin lectura inicial (primer reporte del equipo) deja la celda vacía', () => {
    const [fila] = filasParaExcel([{ ...base, lectura_inicial: null, trabajado: null }]);
    const i = COLUMNAS_EXCEL.findIndex((c) => c.titulo === 'Lectura inicial');
    expect(fila[i]).toBeNull();
    expect(fila[i + 2]).toBeNull();
  });
});
