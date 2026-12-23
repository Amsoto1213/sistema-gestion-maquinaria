import { supabase } from '../../lib/supabase';
import { filtrosAUrl, TIPOS_REPORTE, type TipoReporte } from '../reportes/filtros';

/** HU-40: un reporte que la persona de campo pidió corregir desde su celular. */
export type PedidoCorreccion = {
  tipo: TipoReporte;
  id: string;
  fecha: string;
  persona_id: string;
  persona: string;
  equipo: string | null;
  nota: string;
};

export async function traerPedidos(): Promise<PedidoCorreccion[]> {
  const { data, error } = await supabase.rpc('correcciones_pedidas');
  if (error) throw new Error('No se pudieron cargar los pedidos de corrección.');
  return ((data ?? []) as PedidoCorreccion[]).filter((p) => p.tipo in TIPOS_REPORTE);
}

/** Lleva al reporte de esa persona y ese día, ya abierto para corregirlo. */
export function enlacePedido(p: PedidoCorreccion): string {
  const url = filtrosAUrl({ tipo: p.tipo, persona: p.persona_id, desde: p.fecha, hasta: p.fecha });
  url.set('abrir', p.id);
  return `/reportes?${url.toString()}`;
}
