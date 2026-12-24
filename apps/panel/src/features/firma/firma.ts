import { supabase } from '../../lib/supabase';

export type SolicitudAdjunto = {
  archivo: Blob;
  nombre: string;
  entidad: 'reporte_diario' | 'viaje_material' | 'tanqueo';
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

/** URL firmada y temporal de un adjunto; nunca se guarda (CLAUDE.md, regla 5). */
export async function urlAdjunto(id: string): Promise<string | null> {
  const { data, error } = await supabase.functions.invoke<{ url: string }>(`adjunto-url?id=${encodeURIComponent(id)}`, {
    method: 'GET',
  });
  if (error || !data) return null;
  return data.url;
}
