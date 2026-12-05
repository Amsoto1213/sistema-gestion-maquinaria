import { supabase } from '../../lib/supabase';
import { urlAdjunto } from '../firma/firma';

export type Evidencia = { entidadClientId: string; categoria: string; url: string | null };

/**
 * Fotos y firmas de un reporte y de sus ítems (HU-27), con URL firmada de
 * 10 minutos. Las que aún no llegan desde el celular simplemente no están.
 */
export async function traerEvidencias(clientIds: string[]): Promise<Evidencia[]> {
  if (clientIds.length === 0) return [];
  const { data, error } = await supabase
    .from('adjuntos')
    .select('id, entidad_client_id, categoria, orden')
    .in('entidad_client_id', clientIds)
    .order('orden');
  if (error) throw error;
  return Promise.all(
    (data ?? []).map(async (a) => ({
      entidadClientId: a.entidad_client_id,
      categoria: a.categoria,
      url: await urlAdjunto(a.id),
    })),
  );
}

/** Por client_id y categoría, para encontrar la foto de un ítem o la firma del reporte. */
export function indexarEvidencias(evidencias: Evidencia[]): Map<string, Evidencia> {
  return new Map(evidencias.map((e) => [`${e.entidadClientId}:${e.categoria}`, e]));
}
