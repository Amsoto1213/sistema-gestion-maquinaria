import { supabase } from '../../lib/supabase';
import { MAX_EXPORTAR, POR_PAGINA } from '../reportes/consulta';
import type { Filtros } from '../reportes/filtros';

const COLUMNAS = `
  id, client_id, fecha, material_otro, cantera, m3, hora_cargue, hora_descargue,
  punto_cargue, punto_descargue, receptor_nombre, recibo, numero, observaciones, estado, motivo_revision,
  capturado_en, recibido_en, datos_extra, cuenta_id,
  material:materiales(nombre),
  equipo:equipos(id, codigo, tipo, placa),
  obra:obras(nombre),
  conductor:perfiles!viajes_material_conductor_id_fkey(nombre, usuario),
  hecho_por:perfiles!viajes_material_hecho_por_fkey(nombre)
`;

function consultaBase(f: Filtros) {
  // RLS: solo la administradora ve todos los viajes.
  let q = supabase.from('viajes_material').select(COLUMNAS, { count: 'exact' });
  if (f.obra) q = q.eq('obra_id', f.obra);
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.persona) q = q.eq('conductor_id', f.persona);
  if (f.desde) q = q.gte('fecha', f.desde);
  if (f.hasta) q = q.lte('fecha', f.hasta);
  return q.order('fecha', { ascending: false }).order('capturado_en', { ascending: false });
}

async function traerRango(f: Filtros, desde: number, hasta: number) {
  const { data, error, count } = await consultaBase(f).range(desde, hasta);
  if (error) throw error;
  return { filas: data, total: count ?? 0 };
}

export type ViajeFila = Awaited<ReturnType<typeof traerRango>>['filas'][number];

export function traerPaginaViajes(f: Filtros) {
  const desde = (f.pagina - 1) * POR_PAGINA;
  return traerRango(f, desde, desde + POR_PAGINA - 1);
}

export async function traerTodoViajes(f: Filtros): Promise<ViajeFila[]> {
  const LOTE = 1000;
  const primero = await traerRango(f, 0, LOTE - 1);
  if (primero.total > MAX_EXPORTAR) {
    throw new Error(`Son ${primero.total} viajes. Filtre por fechas u obra para exportar menos de ${MAX_EXPORTAR}.`);
  }
  const filas = [...primero.filas];
  while (filas.length < primero.total) {
    const lote = await traerRango(f, filas.length, filas.length + LOTE - 1);
    if (lote.filas.length === 0) break;
    filas.push(...lote.filas);
  }
  return filas;
}

export type FilaResumen = { fecha: string; conductor: string; obra: string; viajes: number; m3: number };

type FilaParaResumen = {
  fecha: string;
  m3: number;
  estado: string;
  conductor: { nombre: string } | null;
  obra: { nombre: string } | null;
};

/**
 * Total de viajes y m³ por día, conductor y obra (HU-15). Los anulados no
 * cuentan. Orden: el día más reciente primero, luego por conductor.
 */
export function resumirViajes(filas: FilaParaResumen[]): FilaResumen[] {
  const grupos = new Map<string, FilaResumen>();
  for (const v of filas) {
    if (v.estado === 'anulado') continue;
    const conductor = v.conductor?.nombre ?? '—';
    const obra = v.obra?.nombre ?? '—';
    const clave = `${v.fecha}|${conductor}|${obra}`;
    const g = grupos.get(clave) ?? { fecha: v.fecha, conductor, obra, viajes: 0, m3: 0 };
    g.viajes += 1;
    g.m3 = Math.round((g.m3 + Number(v.m3)) * 100) / 100;
    grupos.set(clave, g);
  }
  return [...grupos.values()].sort(
    (a, b) => b.fecha.localeCompare(a.fecha) || a.conductor.localeCompare(b.conductor) || a.obra.localeCompare(b.obra),
  );
}

/** Resumen de todo lo filtrado (no solo la página), con columnas mínimas. */
export async function traerResumenViajes(f: Filtros): Promise<FilaResumen[]> {
  let q = supabase
    .from('viajes_material')
    .select('fecha, m3, estado, conductor:perfiles!viajes_material_conductor_id_fkey(nombre), obra:obras(nombre)');
  if (f.obra) q = q.eq('obra_id', f.obra);
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.persona) q = q.eq('conductor_id', f.persona);
  if (f.desde) q = q.gte('fecha', f.desde);
  if (f.hasta) q = q.lte('fecha', f.hasta);
  const { data, error } = await q.order('fecha', { ascending: false }).limit(MAX_EXPORTAR);
  if (error) throw error;
  return resumirViajes(data ?? []);
}
