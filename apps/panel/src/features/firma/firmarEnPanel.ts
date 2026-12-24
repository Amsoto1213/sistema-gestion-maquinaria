import { supabase } from '../../lib/supabase';
import { formularioAdjunto } from './firma';

/** Quién firma el control diario, y el orden de su imagen (igual que en el celular). */
export type Papel = 'operario' | 'obra';
const ORDEN: Record<Papel, number> = { operario: 1, obra: 2 };

export type DatosFirma = { reporteId: string; clientId: string; papel: Papel; nombre: string; cedula: string; png: Blob | null };

/** Lo primero que falta para poder firmar, en palabras. */
export function faltaParaFirmar(d: Pick<DatosFirma, 'papel' | 'nombre' | 'cedula' | 'png'>): string | null {
  if (d.papel === 'obra' && d.nombre.trim() === '') return 'Escriba el nombre de quien firma.';
  if (d.papel === 'obra' && d.cedula.trim() === '') return 'Escriba la cédula de quien firma.';
  if (!d.png) return 'Falta la firma en el recuadro.';
  return null;
}

/**
 * El operario o el encargado de la obra firma él mismo en esta pantalla. Primero
 * sube la imagen y después deja escrito que se firmó aquí: sin imagen no hay firma.
 */
export async function firmarEnPanel(d: DatosFirma): Promise<void> {
  const falta = faltaParaFirmar(d);
  if (falta || !d.png) throw new Error(falta ?? '');

  // La firma del celular pudo llegar mientras tanto: no se le pasa por encima.
  const [reporte, imagen, sesion] = await Promise.all([
    supabase.from('reportes_diarios').select('representante_firmado_en').eq('id', d.reporteId).single(),
    supabase.from('adjuntos').select('subido_por').eq('entidad', 'reporte_diario').eq('entidad_client_id', d.clientId)
      .eq('categoria', 'firma').eq('orden', ORDEN[d.papel]).maybeSingle(),
    supabase.auth.getSession(),
  ]);
  if (reporte.error || imagen.error) throw new Error('No se pudo revisar el reporte. Revise la conexión e intente de nuevo.');
  const yo = sesion.data.session?.user.id;
  if ((d.papel === 'obra' && reporte.data.representante_firmado_en) || (imagen.data && imagen.data.subido_por !== yo)) {
    throw new Error('Esa firma ya llegó del celular. Actualice la página para verla.');
  }

  const { error: errorSubida } = await supabase.functions.invoke('subir-adjunto', {
    body: formularioAdjunto({
      archivo: d.png, nombre: 'firma.png', entidad: 'reporte_diario', entidadClientId: d.clientId, categoria: 'firma', orden: ORDEN[d.papel],
    }),
  });
  if (errorSubida) throw new Error('No se pudo subir la firma. Revise la conexión e intente de nuevo.');
  const { error } = await supabase.rpc('firmar_en_panel', {
    p_reporte: d.reporteId,
    p_papel: d.papel,
    ...(d.papel === 'obra' ? { p_nombre: d.nombre.trim(), p_cedula: d.cedula.trim() } : {}),
  });
  if (error) throw new Error(error.code === 'P0001' ? error.message : 'No se pudo guardar la firma. Intente de nuevo.');
}

/** Las dos firmas de un viaje o un tanqueo, con el orden del celular: quien recibe y quien lo reporta. */
export type PapelEntrega = 'recibe' | 'reporta';
const ORDEN_ENTREGA: Record<PapelEntrega, number> = { recibe: 1, reporta: 2 };
export type TablaEntrega = 'viajes_material' | 'tanqueos';
const ENTIDAD = { viajes_material: 'viaje_material', tanqueos: 'tanqueo' } as const;

/**
 * Quien recibe, el conductor o el encargado firma él mismo en esta pantalla. La
 * imagen es la firma: quién la subió y cuándo dicen que se hizo en el panel.
 */
export async function firmarEntrega(d: { tabla: TablaEntrega; clientId: string; papel: PapelEntrega; png: Blob | null }): Promise<void> {
  if (!d.png) throw new Error('Falta la firma en el recuadro.');
  const orden = ORDEN_ENTREGA[d.papel];
  const [reporte, imagen] = await Promise.all([
    supabase.from(d.tabla).select('estado').eq('client_id', d.clientId).single(),
    supabase.from('adjuntos').select('id').eq('entidad', ENTIDAD[d.tabla]).eq('entidad_client_id', d.clientId)
      .eq('categoria', 'firma').eq('orden', orden).maybeSingle(),
  ]);
  if (reporte.error || imagen.error) throw new Error('No se pudo revisar el reporte. Revise la conexión e intente de nuevo.');
  if (reporte.data.estado === 'anulado') throw new Error('Ese reporte está anulado.');
  // La firma del celular pudo llegar mientras tanto: no se le pasa por encima.
  if (imagen.data) throw new Error('Ese reporte ya tiene esa firma. Actualice la página para verla.');
  const { error } = await supabase.functions.invoke('subir-adjunto', {
    body: formularioAdjunto({ archivo: d.png, nombre: 'firma.png', entidad: ENTIDAD[d.tabla], entidadClientId: d.clientId, categoria: 'firma', orden }),
  });
  if (error) throw new Error('No se pudo subir la firma. Revise la conexión e intente de nuevo.');
}
