// Bandeja de alertas (HU-09, HU-41): NO APTO, RESTR., novedades de campo y
// vencidas. Las crea el servidor (enviar_preoperacional, reportar_novedad y el
// job de pg_cron).
import { supabase } from '../../lib/supabase';

const COLUMNAS = `
  id, tipo, mensaje, creada_en, vista_en, preoperacional_id, novedad_id,
  equipo:equipos(id, codigo, estado)
`;

async function consultarSinVer() {
  const { data, error } = await supabase
    .from('alertas')
    .select(COLUMNAS)
    .is('vista_en', null)
    .order('creada_en', { ascending: false })
    .limit(100);
  if (error) throw error;
  return data;
}

export type Alerta = Awaited<ReturnType<typeof consultarSinVer>>[number];

/** Las que la administradora no ha visto, NO APTO primero y luego lo más reciente. */
export async function traerAlertasSinVer(): Promise<Alerta[]> {
  return ordenarAlertas(await consultarSinVer());
}

const PRIORIDAD: Record<string, number> = { no_apto: 0, novedad_campo: 1, novedad_vencida: 2, restringido: 3 };

export function ordenarAlertas<T extends { tipo: string; creada_en: string }>(alertas: T[]): T[] {
  return [...alertas].sort((a, b) => {
    const pa = PRIORIDAD[a.tipo] ?? 9;
    const pb = PRIORIDAD[b.tipo] ?? 9;
    if (pa !== pb) return pa - pb;
    return a.creada_en < b.creada_en ? 1 : -1;
  });
}

export const TIPOS_ALERTA: Record<string, { etiqueta: string; clase: string }> = {
  no_apto: { etiqueta: 'NO APTO', clase: 'bg-red-600 text-white' },
  novedad_campo: { etiqueta: 'Novedad', clase: 'bg-amber-100 text-amber-900' },
  restringido: { etiqueta: 'RESTR.', clase: 'bg-amber-500 text-white' },
  novedad_vencida: { etiqueta: 'Vencida', clase: 'bg-red-100 text-red-900' },
};

export async function marcarVistas(ids: number[], perfilId: string): Promise<void> {
  if (ids.length === 0) return;
  const { error } = await supabase
    .from('alertas')
    .update({ vista_en: new Date().toISOString(), vista_por: perfilId })
    .in('id', ids);
  if (error) throw new Error('No se pudieron marcar como vistas.');
}

/**
 * Avisa cuando llega una alerta nueva (Realtime sobre `alertas`, publicada
 * en la migración de programación). Devuelve cómo dejar de escuchar.
 */
export function escucharAlertas(alLlegar: () => void): () => void {
  const canal = supabase
    .channel('alertas-panel')
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'alertas' }, alLlegar)
    .subscribe();
  return () => {
    void supabase.removeChannel(canal);
  };
}
