import { supabase } from '../../lib/supabase';

/** Mensaje de `firma_vigente()` (P0002) cuando la administradora aún no guardó su firma. */
export const SIN_FIRMA = 'Primero guarde su firma en "Mi firma".';

export type ErrorFirma = Error & { sinFirma?: boolean };

export type Resultado = { ok: boolean; texto: string; sinFirma?: boolean };

/** Convierte el error de una RPC que firma (Vo.Bo.) en un mensaje para la pantalla. */
export function errorAlFirmar(error: { code?: string }, respaldo: string): ErrorFirma {
  if (error.code === 'P0002') return Object.assign(new Error(SIN_FIRMA), { sinFirma: true });
  return new Error(respaldo);
}

export type SolicitudAdjunto = {
  archivo: Blob;
  nombre: string;
  entidad: 'firma_perfil' | 'reporte_diario' | 'viaje_material' | 'tanqueo';
  entidadClientId: string;
  categoria: 'firma';
  orden?: number;
};

/** Cuerpo multipart que espera la Edge Function `subir-adjunto`. */
export function formularioAdjunto(s: SolicitudAdjunto): FormData {
  const f = new FormData();
  f.append('archivo', s.archivo, s.nombre);
  f.append('entidad', s.entidad);
  f.append('entidad_client_id', s.entidadClientId);
  f.append('categoria', s.categoria);
  f.append('orden', String(s.orden ?? 1));
  return f;
}

/**
 * Guarda una firma nueva. Primero sube la imagen y después crea la fila en
 * `firmas` con el mismo client_id: así la firma vigente siempre tiene su
 * imagen. El trigger `t10_retirar_anterior` deja la anterior sin vigencia.
 */
export async function guardarFirma(png: Blob, clientId: string = crypto.randomUUID()): Promise<void> {
  const { error: errorSubida } = await supabase.functions.invoke('subir-adjunto', {
    body: formularioAdjunto({ archivo: png, nombre: 'firma.png', entidad: 'firma_perfil', entidadClientId: clientId, categoria: 'firma' }),
  });
  if (errorSubida) throw new Error('No se pudo subir la firma. Revise la conexión e intente de nuevo.');
  const { error } = await supabase.from('firmas').insert({ client_id: clientId });
  if (error) throw new Error('La imagen subió, pero no se pudo guardar la firma. Intente de nuevo.');
}

export type FirmaVigente = { clientId: string; creadaEn: string; url: string | null };

/** La firma vigente de quien entró, con una URL firmada de 10 minutos para verla. */
export async function traerFirmaVigente(perfilId: string): Promise<FirmaVigente | null> {
  const { data: firma, error } = await supabase
    .from('firmas')
    .select('client_id, creada_en')
    .eq('perfil_id', perfilId)
    .eq('vigente', true)
    .maybeSingle();
  if (error) throw error;
  if (!firma) return null;
  const { data: adjunto } = await supabase
    .from('adjuntos')
    .select('id')
    .eq('entidad', 'firma_perfil')
    .eq('entidad_client_id', firma.client_id)
    .maybeSingle();
  const url = adjunto ? await urlAdjunto(adjunto.id) : null;
  return { clientId: firma.client_id, creadaEn: firma.creada_en, url };
}

/** URL firmada y temporal de un adjunto; nunca se guarda (CLAUDE.md, regla 5). */
export async function urlAdjunto(id: string): Promise<string | null> {
  const { data, error } = await supabase.functions.invoke<{ url: string }>(`adjunto-url?id=${encodeURIComponent(id)}`, {
    method: 'GET',
  });
  if (error || !data) return null;
  return data.url;
}

/** Pasa el error de una mutación a un [Resultado]. */
export function resultadoDeError(e: unknown, respaldo: string): Resultado {
  if (e instanceof Error) return { ok: false, texto: e.message, sinFirma: (e as { sinFirma?: boolean }).sinFirma };
  return { ok: false, texto: respaldo };
}
