import { supabase } from '../../lib/supabase';
import type { Database } from '../../lib/database.types';

export type EstadoEquipo = Database['public']['Enums']['estado_equipo'];

export type Tablero = {
  fecha: string;
  equipos: { id: string; codigo: string; tipo: string; estado: EstadoEquipo; obra: string | null; operador: string | null }[];
  sin_preoperacional: Pendiente[];
  sin_control_diario: Pendiente[];
  novedades: {
    abiertas: number;
    vencidas: number;
    criticas: number;
    lista: { id: string; equipo: string; item: string; critico: boolean; abierta_en: string; vence_en: string | null; vencida: boolean | null; veces: number }[];
  };
  vobo_pendientes: {
    total: number;
    restringidos: number;
    lista: { id: string; fecha: string; equipo: string; operador: string; concepto: 'APTO' | 'RESTR' | 'NO_APTO' }[];
  };
  firma_pendientes: { total: number; mas_viejo: string | null };
  solicitudes: { id: string; equipo: string; obra: string | null; solicitante: string; nota: string | null; capturado_en: string }[];
};

export type Pendiente = { persona: string; telefono: string | null; equipo: string; obra: string | null };

export async function traerTablero(obra: string): Promise<Tablero> {
  const { data, error } = await supabase.rpc('tablero_hoy', obra ? { p_obra: obra } : {});
  if (error) throw new Error(error.message || 'No se pudo cargar el tablero.');
  return data as unknown as Tablero;
}

/** Cuántos equipos hay en cada estado, en el orden del tablero (lo peor primero). */
export function conteoEstados(equipos: Tablero['equipos']) {
  const orden: EstadoEquipo[] = ['no_apto', 'restringido', 'varado', 'mantenimiento', 'fuera_servicio', 'operativo'];
  return orden.map((estado) => ({ estado, n: equipos.filter((e) => e.estado === estado).length }));
}

/** Los que necesitan atención: todo lo que no está operativo. */
export function equiposConProblema(equipos: Tablero['equipos']) {
  return equipos.filter((e) => e.estado !== 'operativo');
}

/** "hace 3 h", "hace 2 días": para pedidos y novedades. */
export function haceCuanto(iso: string, ahora = new Date()): string {
  const min = Math.max(0, Math.round((ahora.getTime() - new Date(iso).getTime()) / 60_000));
  if (min < 60) return `hace ${min} min`;
  const h = Math.round(min / 60);
  if (h < 24) return `hace ${h} h`;
  const d = Math.round(h / 24);
  return d === 1 ? 'hace 1 día' : `hace ${d} días`;
}

/** Plazo de una novedad RESTR.: "vence en 5 h", "vencida hace 2 días"; crítica sin plazo: null. */
export function textoVence(venceEn: string | null, ahora = new Date()): string | null {
  if (!venceEn) return null;
  const ms = new Date(venceEn).getTime() - ahora.getTime();
  if (ms < 0) return `vencida ${haceCuanto(venceEn, ahora)}`;
  const h = Math.round(ms / 3_600_000);
  return h < 24 ? `vence en ${h} h` : `vence en ${Math.round(h / 24)} días`;
}
