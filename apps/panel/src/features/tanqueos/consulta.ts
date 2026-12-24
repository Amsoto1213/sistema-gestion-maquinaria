import { supabase } from '../../lib/supabase';
import { MAX_EXPORTAR, POR_PAGINA } from '../reportes/consulta';
import type { Filtros } from '../reportes/filtros';

// Tres FK van a perfiles (despachado_por, entregado_a_id y hecho_por): cada embed nombra la suya.
const COLUMNAS = `
  id, client_id, equipo_id, obra_id, fecha, lectura, combustible, galones, precio_galon, ciudad, valor_cop, recibo, numero, pagado_hyn, entregado_a_nombre,
  estado, motivo_revision, capturado_en, recibido_en, datos_extra,
  equipo:equipos(id, codigo, tipo, placa, unidad),
  obra:obras(nombre),
  despachador:perfiles!tanqueos_despachado_por_fkey(nombre),
  receptor:perfiles!tanqueos_entregado_a_id_fkey(nombre),
  hecho_por:perfiles!tanqueos_hecho_por_fkey(nombre)
`;

function consultaBase(f: Filtros) {
  // RLS: solo la administradora ve todos los tanqueos. "Persona" es quien despachó.
  let q = supabase.from('tanqueos').select(COLUMNAS, { count: 'exact' });
  if (f.obra) q = q.eq('obra_id', f.obra);
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.persona) q = q.eq('despachado_por', f.persona);
  if (f.desde) q = q.gte('fecha', f.desde);
  if (f.hasta) q = q.lte('fecha', f.hasta);
  if (f.pago === 'sin_marcar') q = q.is('pagado_hyn', null);
  else if (f.pago) q = q.eq('pagado_hyn', f.pago === 'hyn');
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

/** Código de la máquina; sin máquina es combustible para la bodega de la obra (HU-34). */
export function textoDestino(t: Pick<TanqueoFila, 'equipo'>): string {
  return t.equipo?.codigo ?? 'Bodega';
}

/**
 * Cuándo fue. Uno creado en el panel sin hora queda a las 12:00 a. m. de su
 * día: esa hora no la escribió nadie, así que no se muestra.
 */
export function horaTanqueo(t: Pick<TanqueoFila, 'fecha' | 'capturado_en' | 'hecho_por'>): string | null {
  const sinHora = t.hecho_por !== null && new Date(t.capturado_en).getTime() === Date.parse(`${t.fecha}T00:00:00-05:00`);
  return sinHora ? null : t.capturado_en;
}

/** Quién recibió: el operador registrado o el nombre escrito. */
export function textoReceptor(t: Pick<TanqueoFila, 'receptor' | 'entregado_a_nombre'>): string {
  return t.entregado_a_nombre ?? t.receptor?.nombre ?? '—';
}

/** Lo que valió: el valor escrito o, si falta, galones × precio. */
export function valorDe(t: Pick<TanqueoFila, 'valor_cop' | 'precio_galon' | 'galones'>): number | null {
  if (t.valor_cop !== null) return Number(t.valor_cop);
  return t.precio_galon !== null ? Number(t.galones) * Number(t.precio_galon) : null;
}

/** Quién pagó el tanqueo (HU-32). */
export function textoPago(pagado: boolean | null): string {
  return pagado === null ? 'Sin marcar' : pagado ? 'H&N' : 'Por cobrar';
}

export type TotalPago = { tanqueos: number; galones: number; valor: number; sinValor: number };
type FilaPago = Pick<TanqueoFila, 'estado' | 'galones' | 'precio_galon' | 'valor_cop' | 'pagado_hyn'>;

/**
 * Galones y valor separados por quién pagó, sin anulados. Sin valor escrito se
 * usa galones × precio; si tampoco hay precio, se cuenta en `sinValor`.
 */
export function totalesPago(filas: FilaPago[]) {
  const nuevo = (): TotalPago => ({ tanqueos: 0, galones: 0, valor: 0, sinValor: 0 });
  const t = { total: nuevo(), hyn: nuevo(), porCobrar: nuevo(), sinMarcar: nuevo() };
  for (const f of filas) {
    if (f.estado === 'anulado') continue;
    const galones = Number(f.galones);
    const valor = valorDe(f);
    const grupo = f.pagado_hyn === null ? t.sinMarcar : f.pagado_hyn ? t.hyn : t.porCobrar;
    for (const g of [t.total, grupo]) {
      g.tanqueos += 1;
      g.galones += galones;
      if (valor === null) g.sinValor += 1;
      else g.valor += valor;
    }
  }
  return t;
}

/** HU-32: marca quién pagó varios tanqueos a la vez. Devuelve cuántos cambiaron. */
export async function marcarPago(ids: string[], pagado: boolean | null): Promise<number> {
  // El generador de tipos no sabe que p_pagado acepta null (= sin marcar).
  const { data, error } = await supabase.rpc('marcar_pago_tanqueos', { p_ids: ids, p_pagado: pagado as boolean });
  if (error) throw new Error(error.message || 'No se pudo marcar quién pagó.');
  return data;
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
