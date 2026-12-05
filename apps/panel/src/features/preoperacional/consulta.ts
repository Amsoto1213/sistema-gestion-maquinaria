import { supabase } from '../../lib/supabase';
import { MAX_EXPORTAR, POR_PAGINA } from '../reportes/consulta';
import type { Filtros } from '../reportes/filtros';

// Dos FK van a perfiles (operador y vobo_por): el embed nombra la del operador.
// De los ítems solo se traen los M: son los que la administradora revisa.
const COLUMNAS = `
  id, fecha, concepto, lectura_inicial, lectura_esperada, lectura_corregida,
  licencia_numero, licencia_vence, estado, motivo_revision,
  vobo_en, autorizado_en, capturado_en, recibido_en,
  equipo:equipos(codigo, tipo, marca, linea, unidad),
  obra:obras(nombre),
  operador:perfiles!preoperacionales_operador_id_fkey(nombre, usuario),
  plantilla:plantillas_inspeccion(codigo_formato),
  items:preoperacional_items(calificacion, observacion, item:plantilla_items(numero, texto, critico))
`;

function consultaBase(f: Filtros) {
  // RLS: solo la administradora ve todos.
  let q = supabase
    .from('preoperacionales')
    .select(COLUMNAS, { count: 'exact' })
    .eq('items.calificacion', 'M');
  if (f.obra) q = q.eq('obra_id', f.obra);
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.persona) q = q.eq('operador_id', f.persona);
  if (f.desde) q = q.gte('fecha', f.desde);
  if (f.hasta) q = q.lte('fecha', f.hasta);
  if (f.vobo === 'pendiente') q = q.is('vobo_en', null).neq('estado', 'anulado');
  if (f.vobo === 'dado') q = q.not('vobo_en', 'is', null);
  return q.order('fecha', { ascending: false }).order('capturado_en', { ascending: false });
}

async function traerRango(f: Filtros, desde: number, hasta: number) {
  const { data, error, count } = await consultaBase(f).range(desde, hasta);
  if (error) throw error;
  return { filas: data, total: count ?? 0 };
}

export type PreoperacionalFila = Awaited<ReturnType<typeof traerRango>>['filas'][number];

export function traerPaginaPreop(f: Filtros) {
  const desde = (f.pagina - 1) * POR_PAGINA;
  return traerRango(f, desde, desde + POR_PAGINA - 1);
}

export async function traerTodoPreop(f: Filtros): Promise<PreoperacionalFila[]> {
  const LOTE = 1000;
  const primero = await traerRango(f, 0, LOTE - 1);
  if (primero.total > MAX_EXPORTAR) {
    throw new Error(
      `Son ${primero.total} preoperacionales. Filtre por fechas u obra para exportar menos de ${MAX_EXPORTAR}.`,
    );
  }
  const filas = [...primero.filas];
  while (filas.length < primero.total) {
    const lote = await traerRango(f, filas.length, filas.length + LOTE - 1);
    if (lote.filas.length === 0) break;
    filas.push(...lote.filas);
  }
  return filas;
}

/**
 * Vo.Bo. en lote con la firma guardada (`dar_vobo_preoperacionales`).
 * autorizadoEn: hora real en que autorizó por teléfono un RESTR.
 */
export async function darVobo(ids: string[], autorizadoEn?: string): Promise<number> {
  const { data, error } = await supabase.rpc('dar_vobo_preoperacionales', {
    p_ids: ids,
    ...(autorizadoEn ? { p_autorizado_en: autorizadoEn } : {}),
  });
  if (error) {
    // firma_vigente() lanza P0002 si la administradora aún no guardó su firma.
    if (error.code === 'P0002') throw new Error('Primero guarde su firma en el perfil.');
    throw new Error('No se pudo dar el Vo.Bo. Revise la conexión e intente de nuevo.');
  }
  return data ?? 0;
}
