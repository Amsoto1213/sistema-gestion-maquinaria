import { supabase } from '../../lib/supabase';
import { urlAdjunto } from '../firma/firma';
import { claveFirma, correcciones, type Cambio, type Recibo, type TipoRecibo } from './comprobantes';

const TABLA: Record<TipoRecibo, string> = { horas: 'reportes_diarios', viajes: 'viajes_material', tanqueos: 'tanqueos' };
// Los identificadores van en la URL: de a 100 cabe sin problema.
const LOTE_IDS = 100;
const LOTE_FILAS = 1000;
const A_LA_VEZ = 8;

const lotes = <T,>(l: T[], tam: number) => Array.from({ length: Math.ceil(l.length / tam) }, (_, i) => l.slice(i * tam, (i + 1) * tam));

export type Soportes = {
  /** clave de la firma → id del adjunto. */
  firmas: Map<string, string>;
  /** Claves de las que se hicieron en la pantalla del panel. */
  enPanel: Set<string>;
  /** id del reporte → última corrección. */
  corregidos: Map<string, string>;
};

/** Qué firmas ya llegaron y qué reportes se corrigieron. Las imágenes se traen solo al descargar. */
export async function traerSoportes(recibos: Recibo[]): Promise<Soportes> {
  const firmas = new Map<string, string>();
  const enPanel = new Set<string>();
  for (const ids of lotes(recibos.map((r) => r.clientId), LOTE_IDS)) {
    const { data, error } = await supabase
      .from('adjuntos').select('id, entidad_client_id, orden, subidor:perfiles!adjuntos_subido_por_fkey(rol)').eq('categoria', 'firma').in('entidad_client_id', ids);
    if (error) throw error;
    for (const a of data) {
      firmas.set(claveFirma(a.entidad_client_id, a.orden), a.id);
      if (a.subidor?.rol === 'admin') enPanel.add(claveFirma(a.entidad_client_id, a.orden));
    }
  }
  const corregidos = new Map<string, string>();
  for (const tipo of Object.keys(TABLA) as TipoRecibo[]) {
    for (const ids of lotes(recibos.filter((r) => r.tipo === tipo).map((r) => r.id), LOTE_IDS)) {
      const cambios: Cambio[] = [];
      for (let i = 0; ; i += LOTE_FILAS) {
        const { data, error } = await supabase
          .from('auditoria').select('registro_id, hecho_en, despues')
          .eq('tabla', TABLA[tipo]).eq('operacion', 'UPDATE').in('registro_id', ids)
          .order('id').range(i, i + LOTE_FILAS - 1);
        if (error) throw error;
        cambios.push(...data);
        if (data.length < LOTE_FILAS) break;
      }
      for (const [id, f] of correcciones(tipo, cambios)) corregidos.set(id, f);
    }
  }
  return { firmas, enPanel, corregidos };
}

async function bajar(id: string): Promise<Uint8Array> {
  const url = await urlAdjunto(id);
  const r = url ? await fetch(url) : null;
  if (!r?.ok) throw new Error('No se pudieron traer todas las firmas. Revise la conexión e intente de nuevo.');
  return new Uint8Array(await r.arrayBuffer());
}

/**
 * Las imágenes de las firmas, de a pocas. Si una que existe no baja, falla: un
 * recibo no puede salir como "sin firma" cuando sí la tiene.
 */
export async function traerImagenes(
  recibos: Recibo[], firmas: Soportes['firmas'], avance: (hechas: number, total: number) => void,
): Promise<Map<string, Uint8Array>> {
  const claves = recibos.flatMap((r) => r.firmas.flatMap((f) => (f.orden === null ? [] : [claveFirma(r.clientId, f.orden)]))).filter((k) => firmas.has(k));
  const imagenes = new Map<string, Uint8Array>();
  avance(0, claves.length);
  for (const grupo of lotes(claves, A_LA_VEZ)) {
    await Promise.all(grupo.map(async (k) => imagenes.set(k, await bajar(firmas.get(k)!))));
    avance(imagenes.size, claves.length);
  }
  return imagenes;
}
