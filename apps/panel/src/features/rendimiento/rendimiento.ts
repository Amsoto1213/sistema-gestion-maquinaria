import { z } from 'zod';
import { filtrosAUrl } from '../reportes/filtros';
import { supabase } from '../../lib/supabase';
import type { Celda } from '../reportes/excel';

export type FilaRendimiento = {
  equipo_id: string;
  codigo: string;
  tipo: string;
  tipo_nombre: string;
  clase: 'mayor' | 'menor';
  unidad: 'h' | 'km' | 'ninguna';
  obra: string | null;
  horas: number;
  dias_reportados: number;
  dias_standby: number;
  dias_novedad: number;
  tanqueos: number;
  galones: number;
  galones_sin_costo: number;
  costo_combustible: number;
  km: number | null;
  gal_hora: number | null;
  km_gal: number | null;
  gal_dia: number | null;
  costo_hora: number | null;
  costo_km: number | null;
  tarifa_hora: number | null;
  valor_cobrado: number | null;
  utilizacion: number | null;
  viajes: number;
  m3: number;
  ciclo_min: number | null;
  a_revisar: number;
  /** Tramos de tanqueo a tanqueo usados; 0 = consumo estimado con el promedio del periodo. */
  tramos: number;
};

const fecha = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);

/** Hoy en Colombia, AAAA-MM-DD. */
export function hoyColombia(ahora = new Date()) {
  return ahora.toLocaleDateString('en-CA', { timeZone: 'America/Bogota' });
}

/** Del 1 del mes a hoy: gal/h es un promedio y con periodos cortos salta. */
export function periodoPorDefecto(ahora = new Date()) {
  const hoy = hoyColombia(ahora);
  return { desde: `${hoy.slice(0, 8)}01`, hasta: hoy };
}

export type FiltrosRendimiento = { desde: string; hasta: string; obra: string };

/** Filtros desde la URL; lo inválido cae al mes en curso y un rango al revés se voltea. */
export function filtrosRendimiento(params: URLSearchParams, ahora = new Date()): FiltrosRendimiento {
  const def = periodoPorDefecto(ahora);
  const desde = fecha.safeParse(params.get('desde')).data ?? def.desde;
  const hasta = fecha.safeParse(params.get('hasta')).data ?? def.hasta;
  const obra = z.uuid().safeParse(params.get('obra')).data ?? '';
  return desde > hasta ? { desde: hasta, hasta: desde, obra } : { desde, hasta, obra };
}

/** Los reportes de donde salen los números de un equipo, con las mismas fechas y obra. */
export function urlReportes(f: Pick<FilaRendimiento, 'equipo_id' | 'unidad' | 'viajes'>, filtros: FiltrosRendimiento): string {
  const tipo = f.unidad === 'ninguna' ? 'tanqueos' : f.viajes > 0 ? 'viajes' : 'control_diario';
  return `/reportes?${filtrosAUrl({ tipo, equipo: f.equipo_id, ...filtros })}`;
}

export async function traerRendimiento(f: FiltrosRendimiento): Promise<FilaRendimiento[]> {
  const { data, error } = await supabase.rpc('rendimiento_equipos', {
    p_desde: f.desde,
    p_hasta: f.hasta,
    ...(f.obra ? { p_obra: f.obra } : {}),
  });
  if (error) throw new Error(error.message || 'No se pudo calcular el rendimiento.');
  return (data ?? []).map((r) => {
    const n = (v: unknown) => (v === null || v === undefined ? null : Number(v));
    return {
      ...r,
      horas: Number(r.horas),
      galones: Number(r.galones),
      galones_sin_costo: Number(r.galones_sin_costo),
      costo_combustible: Number(r.costo_combustible),
      m3: Number(r.m3),
      km: n(r.km),
      gal_hora: n(r.gal_hora),
      km_gal: n(r.km_gal),
      gal_dia: n(r.gal_dia),
      costo_hora: n(r.costo_hora),
      costo_km: n(r.costo_km),
      tarifa_hora: n(r.tarifa_hora),
      valor_cobrado: n(r.valor_cobrado),
      utilizacion: n(r.utilizacion),
      ciclo_min: n(r.ciclo_min),
    } as FilaRendimiento;
  });
}

/** Maquinaria por horas, vehículos por km y menores sin medidor: cada grupo con sus columnas. */
export function agrupar(filas: FilaRendimiento[]) {
  return {
    horas: filas.filter((f) => f.unidad === 'h'),
    km: filas.filter((f) => f.unidad === 'km'),
    menores: filas.filter((f) => f.unidad === 'ninguna'),
  };
}

export function totales(filas: FilaRendimiento[]) {
  const suma = (k: 'horas' | 'galones' | 'costo_combustible' | 'galones_sin_costo' | 'viajes' | 'm3' | 'a_revisar') =>
    filas.reduce((s, f) => s + f[k], 0);
  const cobrado = filas.reduce((s, f) => s + (f.valor_cobrado ?? 0), 0);
  return {
    horas: suma('horas'),
    galones: suma('galones'),
    costo: suma('costo_combustible'),
    sinCosto: suma('galones_sin_costo'),
    cobrado,
    viajes: suma('viajes'),
    m3: suma('m3'),
    aRevisar: suma('a_revisar'),
  };
}

/** Cobrado por hora menos costo de combustible por hora. Null si falta alguno. */
export function diferenciaHora(f: FilaRendimiento): number | null {
  return f.tarifa_hora !== null && f.costo_hora !== null ? f.tarifa_hora - f.costo_hora : null;
}

const decimal = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 2 });
const entero = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 });
export const num = (v: number | null, d = 2) =>
  v === null ? '—' : d === 0 ? entero.format(v) : new Intl.NumberFormat('es-CO', { maximumFractionDigits: d }).format(v);
export const pesos = (v: number | null) => (v === null ? '—' : `$${entero.format(v)}`);
export const porcentaje = (v: number | null) => (v === null ? '—' : `${decimal.format(Math.round(v * 1000) / 10)} %`);

export const COLUMNAS_EXCEL_RENDIMIENTO = [
  { titulo: 'Equipo', ancho: 10 },
  { titulo: 'Tipo', ancho: 22 },
  { titulo: 'Obra actual', ancho: 20 },
  { titulo: 'Unidad', ancho: 7 },
  { titulo: 'Horas trabajadas', ancho: 14 },
  { titulo: 'Km recorridos', ancho: 12 },
  { titulo: 'Días reportados', ancho: 12 },
  { titulo: 'Días con standby', ancho: 13 },
  { titulo: 'Días con novedad', ancho: 13 },
  { titulo: 'Tanqueos', ancho: 9 },
  { titulo: 'Galones', ancho: 10 },
  { titulo: 'Gal/h', ancho: 8 },
  { titulo: 'Km/gal', ancho: 8 },
  { titulo: 'Gal/día', ancho: 8 },
  { titulo: 'Costo combustible', ancho: 15 },
  { titulo: 'Galones sin precio', ancho: 13 },
  { titulo: 'Costo combustible por hora', ancho: 15 },
  { titulo: 'Costo combustible por km', ancho: 14 },
  { titulo: 'Valor hora cobrado', ancho: 14 },
  { titulo: 'Diferencia por hora', ancho: 14 },
  { titulo: 'Valor cobrado', ancho: 14 },
  { titulo: 'Utilización', ancho: 10 },
  { titulo: 'Viajes', ancho: 8 },
  { titulo: 'm³', ancho: 8 },
  { titulo: 'Ciclo promedio (min)', ancho: 12 },
  { titulo: 'Reportes a revisar', ancho: 12 },
  { titulo: 'Consumo medido', ancho: 16 },
] as const;

export function filasExcelRendimiento(filas: FilaRendimiento[]): Celda[][] {
  return filas.map((f) => [
    f.codigo, f.tipo_nombre, f.obra ?? '', f.unidad === 'ninguna' ? '' : f.unidad,
    f.horas, f.km, f.dias_reportados, f.dias_standby, f.dias_novedad, f.tanqueos, f.galones,
    f.gal_hora, f.km_gal, f.gal_dia, f.costo_combustible, f.galones_sin_costo || null,
    f.costo_hora, f.costo_km, f.tarifa_hora, diferenciaHora(f), f.valor_cobrado,
    f.utilizacion === null ? null : Math.round(f.utilizacion * 1000) / 1000,
    f.viajes || null, f.m3 || null, f.ciclo_min, f.a_revisar || null,
    medicion(f),
  ]);
}

/** Consumo medido de tanqueo a tanqueo, o estimado con el promedio (sin dos tanqueos con lectura). */
export function medicion(f: FilaRendimiento): string {
  if (f.unidad === 'ninguna' || f.galones === 0) return '';
  return f.tramos > 0 ? 'Tanqueo a tanqueo' : 'Estimado';
}

/** "≈ " delante de un consumo estimado. */
export const marcaEstimado = (f: FilaRendimiento, valor: number | null) => (valor !== null && f.tramos === 0 ? '≈ ' : '');
