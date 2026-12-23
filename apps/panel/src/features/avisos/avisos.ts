// Reportes que el servidor rechazó y todavía no llegaron (vista envios_sin_resolver).
// El celular manda el aviso aparte; cuando el reporte por fin llega, sale solo de la vista.
import { supabase } from '../../lib/supabase';
import type { Database } from '../../lib/database.types';
import { NOVEDADES } from '../reportes/formato';

export type AvisoEnvio = Database['public']['Views']['envios_sin_resolver']['Row'];

/** Mismo tope que la app de campo (ColaSalidaRepository.maxIntentos). */
export const MAX_INTENTOS = 5;

const TIPOS: Record<string, string> = {
  reporte_diario: 'Control diario',
  preoperacional: 'Preoperacional',
  viaje_material: 'Viaje de volqueta',
  tanqueo: 'Tanqueo',
  solicitud_combustible: 'Pedido de combustible',
  firma_obra: 'Firma de la obra',
  novedad: 'Novedad',
};

export async function traerAvisos(): Promise<AvisoEnvio[]> {
  const { data, error } = await supabase
    .from('envios_sin_resolver')
    .select('*')
    .order('ultimo_aviso_en', { ascending: false });
  if (error) throw error;
  return data;
}

export function textoTipo(tipo: string | null): string {
  return (tipo && TIPOS[tipo]) ?? tipo ?? '';
}

export function textoEstadoAviso(intentos: number | null, detenido: boolean | null): string {
  if (detenido) return 'Detenido: el operador debe pulsar Reintentar';
  return `Reintentando (${intentos ?? 0} de ${MAX_INTENTOS})`;
}

/** Lo que la persona llenó, en una línea. */
export function resumenDatos(tipo: string | null, datos: unknown): string {
  if (!datos || typeof datos !== 'object' || Array.isArray(datos)) return '';
  const d = datos as Record<string, unknown>;
  if (tipo === 'preoperacional') {
    const conceptos: Record<string, string> = { APTO: 'APTO', RESTR: 'RESTR.', NO_APTO: 'NO APTO' };
    const malos = Array.isArray(d.items_malos) ? d.items_malos.length : 0;
    const concepto = typeof d.concepto_celular === 'string' ? (conceptos[d.concepto_celular] ?? d.concepto_celular) : '';
    return [concepto, malos > 0 ? `${malos} ${malos === 1 ? 'ítem' : 'ítems'} en M` : ''].filter(Boolean).join(' · ');
  }
  if (tipo === 'viaje_material') {
    return [typeof d.m3 === 'number' ? `${d.m3.toLocaleString('es-CO')} m³` : '', typeof d.receptor_nombre === 'string' ? `recibió ${d.receptor_nombre}` : '']
      .filter(Boolean)
      .join(' · ');
  }
  if (tipo === 'tanqueo') {
    return typeof d.galones === 'number' ? `${d.galones.toLocaleString('es-CO')} gal ${d.combustible === 'gasolina' ? 'gasolina' : 'ACPM'}` : '';
  }
  if (tipo === 'novedad') return typeof d.descripcion === 'string' ? `“${d.descripcion}”` : '';
  if (tipo === 'solicitud_combustible') return typeof d.nota === 'string' ? `“${d.nota}”` : '';
  if (tipo === 'firma_obra') {
    const n = Array.isArray(d.reportes) ? d.reportes.length : 0;
    return `${typeof d.nombre === 'string' ? d.nombre : ''} firmó ${n} ${n === 1 ? 'control diario' : 'controles diarios'}`.trim();
  }
  if (tipo !== 'reporte_diario') return '';
  const partes: string[] = [];
  if (typeof d.lectura_final === 'number') partes.push(`Final ${d.lectura_final.toLocaleString('es-CO')}`);
  if (Array.isArray(d.novedades) && d.novedades.length > 0) {
    partes.push(
      d.novedades
        .map((n) => (n === 'otro' && typeof d.novedad_otro === 'string' ? `Otro: ${d.novedad_otro}` : (NOVEDADES[String(n)] ?? String(n))))
        .join(', '),
    );
  }
  if (typeof d.observaciones === 'string' && d.observaciones.trim()) partes.push(`“${d.observaciones.trim()}”`);
  return partes.join(' · ');
}
