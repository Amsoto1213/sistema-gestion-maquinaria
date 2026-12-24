import { supabase } from '../../lib/supabase';
import { urlAdjunto } from '../firma/firma';

export type Evidencia = { entidadClientId: string; categoria: string; orden: number; url: string | null; /** Se firmó en la pantalla del panel: con qué usuario y cuándo. */ enPanel?: { usuario: string; cuando: string } | null };

/**
 * Fotos y firmas de un reporte y de sus ítems (HU-27), con URL firmada de
 * 10 minutos. Las que aún no llegan desde el celular simplemente no están.
 */
export async function traerEvidencias(clientIds: string[]): Promise<Evidencia[]> {
  if (clientIds.length === 0) return [];
  const { data, error } = await supabase
    .from('adjuntos')
    .select('id, entidad_client_id, categoria, orden, creado_en, subidor:perfiles!adjuntos_subido_por_fkey(nombre, rol)')
    .in('entidad_client_id', clientIds)
    .order('orden');
  if (error) throw error;
  return Promise.all(
    (data ?? []).map(async (a) => ({
      entidadClientId: a.entidad_client_id,
      categoria: a.categoria,
      orden: a.orden,
      url: await urlAdjunto(a.id),
      // La administradora no reporta desde el celular: lo que sube ella se hizo en el panel.
      enPanel: a.subidor?.rol === 'admin' ? { usuario: a.subidor.nombre, cuando: a.creado_en } : null,
    })),
  );
}

/** Por client_id y categoría, para encontrar la foto de un ítem o la firma del reporte. */
export function indexarEvidencias(evidencias: Evidencia[]): Map<string, Evidencia> {
  return new Map(evidencias.map((e) => [`${e.entidadClientId}:${e.categoria}`, e]));
}

/**
 * Cada reporte lleva hasta dos firmas. Control diario (HU-37): 1 el operario, 2 el
 * representante de la obra. Viajes y tanqueos: 1 quien recibe, 2 el conductor o el
 * encargado que lo reporta (HU-38).
 */
const ORDEN_FIRMA = { operario: 1, representante: 2, recibe: 1, reporta: 2 } as const;

export function firmaDe(evidencias: Evidencia[], quien: keyof typeof ORDEN_FIRMA): string | null {
  return laFirma(evidencias, quien)?.url ?? null;
}

/** La firma aunque su imagen no haya podido cargar. */
export function laFirma(evidencias: Evidencia[], quien: keyof typeof ORDEN_FIRMA): Evidencia | undefined {
  return evidencias.find((e) => e.categoria === 'firma' && e.orden === ORDEN_FIRMA[quien]);
}
