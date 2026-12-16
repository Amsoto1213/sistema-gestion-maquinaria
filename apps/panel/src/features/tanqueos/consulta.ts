import { supabase } from '../../lib/supabase';
import { MAX_EXPORTAR, POR_PAGINA } from '../reportes/consulta';
import type { Filtros } from '../reportes/filtros';

// Dos FK van a perfiles (despachado_por y entregado_a_id): cada embed nombra la suya.
const COLUMNAS = `
  id, client_id, fecha, lectura, combustible, galones, precio_galon, valor_cop, recibo, entregado_a_nombre,
  estado, motivo_revision, capturado_en, recibido_en,
  equipo:equipos(codigo, tipo, placa, unidad),
  obra:obras(nombre),
  despachador:perfiles!tanqueos_despachado_por_fkey(nombre),
  receptor:perfiles!tanqueos_entregado_a_id_fkey(nombre)
`;

function consultaBase(f: Filtros) {
  // RLS: solo la administradora ve todos los tanqueos. "Persona" es quien despachó.
  let q = supabase.from('tanqueos').select(COLUMNAS, { count: 'exact' });
  if (f.obra) q = q.eq('obra_id', f.obra);
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.persona) q = q.eq('despachado_por', f.persona);
  if (f.desde) q = q.gte('fecha', f.desde);
  if (f.hasta) q = q.lte('fecha', f.hasta);
  return q.order('fecha', { ascending: false }).order('capturado_en', { ascending: false });
}

async function traerRango(f: Filtros, desde: number, hasta: number) {
  const { data, error, count } = await consultaBase(f).range(desde, hasta);
  if (error) throw error;
  return { filas: data, total: count ?? 0 };
}

export type TanqueoFila = Awaited<ReturnType<typeof traerRango>>['filas'][number];

export function traerPaginaTanqueos(f: Filtros) {
  const desde = (f.pagina - 1) * POR_PAGINA;
  return traerRango(f, desde, desde + POR_PAGINA - 1);
}

export async function traerTodoTanqueos(f: Filtros): Promise<TanqueoFila[]> {
  const LOTE = 1000;
  const primero = await traerRango(f, 0, LOTE - 1);
  if (primero.total > MAX_EXPORTAR) {
    throw new Error(`Son ${primero.total} tanqueos. Filtre por fechas u obra para exportar menos de ${MAX_EXPORTAR}.`);
  }
  const filas = [...primero.filas];
  while (filas.length < primero.total) {
    const lote = await traerRango(f, filas.length, filas.length + LOTE - 1);
    if (lote.filas.length === 0) break;
    filas.push(...lote.filas);
  }
  return filas;
}

/** Quién recibió: el operador registrado o el nombre escrito. */
export function textoReceptor(t: Pick<TanqueoFila, 'receptor' | 'entregado_a_nombre'>): string {
  return t.entregado_a_nombre ?? t.receptor?.nombre ?? '—';
}

/** Pedidos de combustible pendientes (HU-14/HU-16), el más viejo primero. */
export async function traerPedidosPendientes() {
  const { data, error } = await supabase
    .from('solicitudes_combustible')
    .select(
      'id, nota, capturado_en, equipo:equipos(codigo, tipo), obra:obras(nombre), solicitante:perfiles!solicitudes_combustible_solicitante_id_fkey(nombre)',
    )
    .eq('estado', 'pendiente')
    .order('capturado_en');
  if (error) throw error;
  return data ?? [];
}

/** "hace 5 min", "hace 2 h", "hace 1 día". */
export function haceCuanto(iso: string, ahora = new Date()): string {
  const min = Math.max(1, Math.floor((ahora.getTime() - new Date(iso).getTime()) / 60_000));
  if (min < 60) return `hace ${min} min`;
  const h = Math.floor(min / 60);
  if (h < 24) return `hace ${h} h`;
  const d = Math.floor(h / 24);
  return `hace ${d} ${d === 1 ? 'día' : 'días'}`;
}
