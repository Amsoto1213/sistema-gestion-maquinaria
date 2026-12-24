// Novedades abiertas (del preoperacional y las que reporta la gente de campo,
// HU-41) y su cierre con orden de trabajo
// (HU-09: "solo la administradora libera un equipo No apto, registrando
// orden de trabajo y mecánico").
import { supabase } from '../../lib/supabase';

// Dos FK van a preoperacionales (donde se abrió y el último que la repitió):
// el embed nombra cada una para traer quién hizo cada reporte.
const COLUMNAS = `
  id, origen, client_id, tipo, critico, descripcion, bloqueada_en, abierta_en, vence_en, veces_reportada, alerta_vencida_en,
  equipo:equipos(id, codigo, tipo, estado),
  obra:obras(nombre),
  reporta:perfiles!novedades_reportada_por_fkey(nombre),
  item:plantilla_items(numero, texto),
  apertura:preoperacionales!novedades_preoperacional_id_fkey(operador:perfiles!preoperacionales_operador_id_fkey(nombre)),
  ultimo:preoperacionales!novedades_ultimo_preoperacional_id_fkey(operador:perfiles!preoperacionales_operador_id_fkey(nombre))
`;

async function consultar() {
  const { data, error } = await supabase
    .from('novedades')
    .select(COLUMNAS)
    .eq('estado', 'abierta')
    .order('abierta_en', { ascending: true });
  if (error) throw error;
  return data;
}

export type Novedad = Awaited<ReturnType<typeof consultar>>[number];

export type GrupoEquipo = { equipoId: string; codigo: string; tipo: string; estado: string; novedades: Novedad[] };

const PRIORIDAD_ESTADO: Record<string, number> = {
  no_apto: 0,
  fuera_servicio: 1,
  mantenimiento: 2,
  varado: 3,
  restringido: 4,
  operativo: 5,
};

/** Reportada en campo y la administradora aún no decide. */
export const porDecidir = (n: Pick<Novedad, 'origen' | 'critico'>) => n.origen === 'campo' && !n.critico;

export const TIPOS_CAMPO: Record<string, string> = { dano: 'Daño', inconveniente: 'Inconveniente' };

/** Una fila por equipo; No apto primero, después los que esperan una decisión, luego por estado y código. Dentro, las críticas y las más viejas primero. */
export function agruparPorEquipo(novedades: Novedad[]): GrupoEquipo[] {
  const grupos = new Map<string, GrupoEquipo>();
  for (const n of novedades) {
    if (!n.equipo) continue;
    const g = grupos.get(n.equipo.id) ?? {
      equipoId: n.equipo.id,
      codigo: n.equipo.codigo,
      tipo: n.equipo.tipo,
      estado: n.equipo.estado,
      novedades: [],
    };
    g.novedades.push(n);
    grupos.set(n.equipo.id, g);
  }
  for (const g of grupos.values()) {
    const orden = (n: Novedad) => (n.critico ? 0 : porDecidir(n) ? 1 : 2);
    g.novedades.sort((a, b) => orden(a) - orden(b) || (a.abierta_en < b.abierta_en ? -1 : 1));
  }
  return [...grupos.values()].sort((a, b) => {
    const prioridad = (g: GrupoEquipo) =>
      g.estado !== 'no_apto' && g.novedades.some(porDecidir) ? 0.5 : (PRIORIDAD_ESTADO[g.estado] ?? 9);
    const pa = prioridad(a);
    const pb = prioridad(b);
    return pa !== pb ? pa - pb : a.codigo.localeCompare(b.codigo);
  });
}

export async function traerNovedadesAbiertas(): Promise<GrupoEquipo[]> {
  return agruparPorEquipo(await consultar());
}

/**
 * Quién reportó la novedad: el operador del preoperacional donde se abrió y,
 * si otro la volvió a reportar después, también el último.
 */
export function textoReportadaPor(n: Pick<Novedad, 'apertura' | 'ultimo'> & { reporta?: Novedad['reporta'] }): string {
  if (n.reporta) return `Reportó ${n.reporta.nombre}`;
  const primero = n.apertura?.operador?.nombre;
  const ultimo = n.ultimo?.operador?.nombre;
  if (!primero) return ultimo ? `Último reporte: ${ultimo}` : '';
  return ultimo && ultimo !== primero ? `Reportó ${primero} · último reporte: ${ultimo}` : `Reportó ${primero}`;
}

/** "hace 3 días", "vence en 5 h", "venció hace 2 h": en horas o días, sin segundos. */
export function textoPlazo(n: Pick<Novedad, 'critico' | 'vence_en'>, ahora: Date): string {
  if (n.critico) return 'Bloquea el equipo';
  if (!n.vence_en) return '';
  const horas = Math.round((new Date(n.vence_en).getTime() - ahora.getTime()) / 3_600_000);
  const cuanto = (h: number) => (h >= 48 ? `${Math.round(h / 24)} días` : `${h} h`);
  return horas >= 0 ? `Vence en ${cuanto(horas)}` : `Venció hace ${cuanto(-horas)}`;
}

export function textoAntiguedad(abiertaEn: string, ahora: Date): string {
  const horas = Math.floor((ahora.getTime() - new Date(abiertaEn).getTime()) / 3_600_000);
  if (horas < 24) return `${Math.max(horas, 0)} h`;
  const dias = Math.floor(horas / 24);
  return dias === 1 ? '1 día' : `${dias} días`;
}

export const ESTADOS_EQUIPO: Record<string, { etiqueta: string; clase: string }> = {
  no_apto: { etiqueta: 'No apto', clase: 'bg-red-600 text-white' },
  restringido: { etiqueta: 'Restringido', clase: 'bg-amber-500 text-white' },
  varado: { etiqueta: 'Varado', clase: 'bg-slate-600 text-white' },
  mantenimiento: { etiqueta: 'Mantenimiento', clase: 'bg-slate-500 text-white' },
  fuera_servicio: { etiqueta: 'Fuera de servicio', clase: 'bg-slate-800 text-white' },
  operativo: { etiqueta: 'Operativo', clase: 'bg-emerald-600 text-white' },
};

export async function cerrarNovedad(id: string, ordenTrabajo: string, mecanico: string, corregidaEn?: string) {
  const { error } = await supabase.rpc('cerrar_novedad', {
    p_id: id,
    p_orden_trabajo: ordenTrabajo.trim(),
    p_mecanico_nombre: mecanico.trim(),
    ...(corregidaEn ? { p_corregida_en: corregidaEn } : {}),
  });
  if (error) throw new Error(error.message.includes('ya cerrada') ? 'Esa novedad ya estaba cerrada.' : 'No se pudo cerrar la novedad.');
}

/**
 * Libera un equipo No apto: cierra de una vez sus fallas críticas abiertas con la
 * misma orden de trabajo. El celular del operador deja de estar bloqueado ese día
 * sin repetir el preoperacional. Devuelve cuántas novedades cerró.
 */
export async function liberarEquipo(equipoId: string, ordenTrabajo: string, mecanico: string, corregidaEn?: string) {
  const { data, error } = await supabase.rpc('liberar_equipo', {
    p_equipo: equipoId,
    p_orden_trabajo: ordenTrabajo.trim(),
    p_mecanico_nombre: mecanico.trim(),
    ...(corregidaEn ? { p_corregida_en: corregidaEn } : {}),
  });
  if (error) {
    throw new Error(
      error.message.includes('fallas críticas') ? 'Ese equipo ya no tiene fallas críticas abiertas.' : 'No se pudo liberar el equipo.',
    );
  }
  return data;
}

/** Bloquear por una novedad de campo: el equipo queda No apto hasta liberarlo con orden de trabajo. */
export async function bloquearPorNovedad(id: string) {
  const { error } = await supabase.rpc('bloquear_por_novedad', { p_id: id });
  if (error) throw new Error(error.message.includes('ya estaba') ? error.message : 'No se pudo bloquear el equipo.');
}

export type CierreCampo = 'resuelta' | 'descartada';

/** Cerrar una de campo que no bloqueó. No se borra: queda en el historial con la nota. */
export async function resolverNovedad(id: string, cierre: CierreCampo, nota: string) {
  const { error } = await supabase.rpc('resolver_novedad', { p_id: id, p_cierre: cierre, p_nota: nota.trim() });
  if (error) throw new Error(error.message.includes('ya cerrada') ? 'Esa novedad ya estaba cerrada.' : 'No se pudo guardar.');
}
