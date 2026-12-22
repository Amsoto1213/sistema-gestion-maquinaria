import { supabase } from '../../lib/supabase';
import { errorAlFirmar } from '../firma/firma';
import type { Filtros } from './filtros';

export const POR_PAGINA = 50;

/** Tope de la exportación: más que esto pide filtrar antes. */
export const MAX_EXPORTAR = 10_000;

// Dos FK van a perfiles (operador y firmado_por): el embed nombra la del operador.
const COLUMNAS = `
  id, fecha, lectura_inicial, lectura_final, trabajado, hubo_standby,
  novedades, novedad_otro, observaciones, estado, motivo_revision,
  firmado_en, capturado_en, recibido_en, actividad_otra, recibo, datos_extra,
  actividad:actividades(nombre),
  equipo:equipos(id, codigo, tipo, marca, linea, unidad, tarifa:tarifas_equipo(tarifa_hora)),
  obra:obras(nombre, responsable, contratista),
  operador:perfiles!reportes_diarios_operador_id_fkey(nombre, usuario)
`;

function consultaBase(f: Filtros) {
  // RLS: solo la administradora ve todos los reportes; aquí no se filtra por rol.
  let q = supabase.from('reportes_diarios').select(COLUMNAS, { count: 'exact' });
  if (f.obra) q = q.eq('obra_id', f.obra);
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.persona) q = q.eq('operador_id', f.persona);
  if (f.desde) q = q.gte('fecha', f.desde);
  if (f.hasta) q = q.lte('fecha', f.hasta);
  return q.order('fecha', { ascending: false }).order('capturado_en', { ascending: false });
}

async function traerRango(f: Filtros, desde: number, hasta: number) {
  const { data, error, count } = await consultaBase(f).range(desde, hasta);
  if (error) throw error;
  return { filas: data, total: count ?? 0 };
}

export type ReporteDiarioFila = Awaited<ReturnType<typeof traerRango>>['filas'][number];

export function traerPagina(f: Filtros) {
  const desde = (f.pagina - 1) * POR_PAGINA;
  return traerRango(f, desde, desde + POR_PAGINA - 1);
}

/**
 * Todo lo que cumple el filtro, de a 1000 (el máximo que PostgREST entrega
 * por llamada). Falla si pasa de [MAX_EXPORTAR].
 */
export async function traerTodo(f: Filtros): Promise<ReporteDiarioFila[]> {
  const LOTE = 1000;
  const primero = await traerRango(f, 0, LOTE - 1);
  if (primero.total > MAX_EXPORTAR) {
    throw new Error(`Son ${primero.total} reportes. Filtre por fechas u obra para exportar menos de ${MAX_EXPORTAR}.`);
  }
  const filas = [...primero.filas];
  while (filas.length < primero.total) {
    const lote = await traerRango(f, filas.length, filas.length + LOTE - 1);
    if (lote.filas.length === 0) break;
    filas.push(...lote.filas);
  }
  return filas;
}

export type Opcion = { id: string; etiqueta: string };

/** Listas para los selectores de obra, equipo y persona. */
export async function traerCatalogos(): Promise<{ obras: Opcion[]; equipos: Opcion[]; personas: Opcion[] }> {
  const [obras, equipos, personas] = await Promise.all([
    supabase.from('obras').select('id, nombre').order('nombre'),
    supabase.from('equipos').select('id, codigo, tipo').order('codigo'),
    supabase.from('perfiles').select('id, nombre').neq('rol', 'admin').order('nombre'),
  ]);
  for (const r of [obras, equipos, personas]) if (r.error) throw r.error;
  return {
    obras: (obras.data ?? []).map((o) => ({ id: o.id, etiqueta: o.nombre })),
    equipos: (equipos.data ?? []).map((e) => ({ id: e.id, etiqueta: `${e.codigo} · ${e.tipo}` })),
    personas: (personas.data ?? []).map((p) => ({ id: p.id, etiqueta: p.nombre })),
  };
}

/** Firma en lote los controles diarios con la firma vigente de la administradora. */
export async function firmarReportes(ids: string[]): Promise<number> {
  const { data, error } = await supabase.rpc('firmar_reportes_diarios', { p_ids: ids });
  if (error) throw errorAlFirmar(error, 'No se pudieron firmar los controles. Revise la conexión e intente de nuevo.');
  return data ?? 0;
}
