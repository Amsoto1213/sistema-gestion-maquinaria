import { supabase } from '../../lib/supabase';
import type { Bloque, HojaGeneral } from '../general/general';
import type { FiltrosGeneral } from '../general/consulta';
import type { Celda } from '../reportes/excel';
import { fechaCorta, textoRecibo } from '../reportes/formato';

/** HU-36: cuentas de cobro. Lo que se cobra lo suma y lo congela el servidor. */
export type Pendiente = {
  tipo: 'horas' | 'viajes';
  equipo_id: string;
  codigo: string;
  equipo: string;
  origen: string | null;
  destino: string | null;
  cantidad: number;
  valor_unitario: number | null;
  reportes: number;
  standby: number;
  a_revisar: number;
  ids: string[];
};
export type Combustible = { tanqueos: number; galones: number; valor: number; pagado_hyn: number; sin_marcar: number };
export type PorCobrar = {
  renglones: Pendiente[];
  /** Cuentas sin anular que ya llevan alguno de estos reportes. Solo para avisar. */
  en_otras_cuentas: { id: string; numero: number; reportes: number }[];
  sin_horas: number;
  combustible: Combustible;
  siguiente: number;
  primera: boolean;
  contratista: string | null;
};

export async function traerPendiente(f: FiltrosGeneral): Promise<PorCobrar> {
  const { data, error } = await supabase.rpc('cobro_pendiente', {
    p_desde: f.desde,
    p_hasta: f.hasta,
    ...(f.obra ? { p_obra: f.obra } : {}),
    ...(f.equipo ? { p_equipo: f.equipo } : {}),
  });
  if (error) throw new Error(error.message || 'No se pudo calcular lo que falta por cobrar.');
  return data as unknown as PorCobrar;
}

/** Cada renglón se reconoce por la máquina y el recorrido. */
export const claveDe = (r: Pendiente) => [r.tipo, r.equipo_id, r.origen, r.destino].join('|');

export const descripcionDe = (r: Pendiente) =>
  r.tipo === 'horas' ? `Horas de ${r.equipo} ${r.codigo}` : `Viajes de ${r.equipo} ${r.codigo}: ${r.origen} a ${r.destino}`;

/** '150.000', '150000' o '$ 150.000' → 150000. Son pesos: sin decimales. */
export function leerPesos(texto: string): number | null {
  const t = texto.replace(/[$\s]/g, '');
  if (!/^(\d+|\d{1,3}(\.\d{3})+)$/.test(t)) return null;
  return Number(t.replaceAll('.', ''));
}

/** Cantidad con coma o punto decimal. */
export function leerCantidad(texto: string): number | null {
  const t = texto.trim();
  if (!/^\d+([.,]\d+)?$/.test(t)) return null;
  const n = Number(t.replace(',', '.'));
  return n > 0 ? n : null;
}

export type Otro = { clave: string; descripcion: string; cantidad: string; valor: string };
export type Borrador = {
  cobrar_a: string;
  nit: string;
  notas: string;
  numero: string;
  /** Valor unitario escrito, por clave de renglón. */
  valores: Record<string, string>;
  /** Claves de los renglones que no van en esta cuenta. */
  fuera: string[];
  otros: Otro[];
};

export const valorTexto = (r: Pendiente, b: Borrador) =>
  b.valores[claveDe(r)] ?? (r.valor_unitario === null ? '' : String(r.valor_unitario));

export const subtotal = (cantidad: number | null, valor: number | null) =>
  cantidad === null || valor === null ? null : Math.round(cantidad * valor);

export function totalBorrador(pendientes: Pendiente[], b: Borrador): number {
  const reportes = pendientes
    .filter((r) => !b.fuera.includes(claveDe(r)))
    .map((r) => subtotal(r.cantidad, leerPesos(valorTexto(r, b))));
  const otros = b.otros.map((o) => subtotal(leerCantidad(o.cantidad), leerPesos(o.valor)));
  return [...reportes, ...otros].reduce<number>((s, v) => s + (v ?? 0), 0);
}

/** Lo que se manda a crear_cuenta_cobro, o lo primero que falta en palabras. */
export function armarCuenta(id: string, f: FiltrosGeneral, p: PorCobrar, b: Borrador) {
  const error = (e: string) => ({ ok: false as const, error: e });
  if (b.cobrar_a.trim() === '') return error('Escriba a quién se le cobra.');
  if (p.primera && !/^[1-9]\d{0,8}$/.test(b.numero.trim())) return error('El número de la cuenta debe ser un número entero.');
  const renglones: Record<string, unknown>[] = [];
  for (const r of p.renglones) {
    if (b.fuera.includes(claveDe(r))) continue;
    const valor = leerPesos(valorTexto(r, b));
    if (valor === null) return error(`Revise el valor de ${descripcionDe(r)}, o quítelo de la cuenta.`);
    renglones.push({
      tipo: r.tipo, equipo_id: r.equipo_id, origen: r.origen, destino: r.destino,
      cantidad: r.cantidad, valor_unitario: valor, ids: r.ids,
    });
  }
  for (const o of b.otros) {
    const cantidad = leerCantidad(o.cantidad), valor = leerPesos(o.valor);
    if (o.descripcion.trim() === '' || cantidad === null || valor === null)
      return error('Complete la descripción, la cantidad y el valor de cada renglón agregado.');
    renglones.push({ tipo: 'otro', descripcion: o.descripcion.trim(), cantidad, valor_unitario: valor });
  }
  if (renglones.length === 0) return error('La cuenta no tiene nada que cobrar.');
  return {
    ok: true as const,
    cuenta: {
      id, cobrar_a: b.cobrar_a, nit: b.nit, notas: b.notas, obra_id: f.obra, equipo_id: f.equipo,
      desde: f.desde, hasta: f.hasta, renglones,
      ...(p.primera ? { numero: Number(b.numero) } : {}),
    },
  };
}

export async function crearCuenta(cuenta: Record<string, unknown>): Promise<string> {
  const { data, error } = await supabase.rpc('crear_cuenta_cobro', { p: cuenta as never });
  if (error) throw new Error(error.message || 'No se pudo guardar la cuenta.');
  return data;
}

export async function anularCuenta(id: string, motivo: string) {
  const { error } = await supabase.rpc('anular_cuenta_cobro', { p_id: id, p_motivo: motivo.trim() });
  if (error) throw new Error(error.message || 'No se pudo anular la cuenta.');
}

// Cuentas guardadas ------------------------------------------------------------------

export type DetalleReporte = {
  fecha: string;
  recibo: string | null;
  /** Falta en las cuentas de antes de la HU-38. */
  numero?: number;
  cantidad: number;
  inicial?: number;
  final?: number;
  standby?: boolean;
  material?: string | null;
  m3?: number;
};
export type Renglon = {
  tipo: 'horas' | 'viajes' | 'otro';
  descripcion: string;
  codigo?: string;
  cantidad: number;
  unidad: string;
  valor_unitario: number;
  valor: number;
  detalle: DetalleReporte[];
};

const COLUMNAS = `
  id, numero, cobrar_a, nit, notas, desde, hasta, renglones, combustible, total, creada_en, anulada_en, motivo_anulacion,
  obra_id, equipo_id, obra:obras(nombre), equipo:equipos(codigo, tipo)` as const;

const consulta = () => supabase.from('cuentas_cobro').select(COLUMNAS);
type Fila = NonNullable<Awaited<ReturnType<typeof consulta>>['data']>[number];
export type Cuenta = Omit<Fila, 'renglones' | 'combustible'> & { renglones: Renglon[]; combustible: Combustible };

export async function traerCuentas(): Promise<Cuenta[]> {
  const { data, error } = await consulta().order('numero', { ascending: false }).limit(500);
  if (error) throw new Error(error.message || 'No se pudieron traer las cuentas.');
  return data as unknown as Cuenta[];
}

/** Con los reportes que lleva, para sus comprobantes. */
export async function traerCuenta(id: string): Promise<Cuenta & { reportes: string[] }> {
  const { data, error } = await supabase.from('cuentas_cobro').select(`${COLUMNAS}, reportes`).eq('id', id).single();
  if (error) throw new Error(error.message || 'No se encontró la cuenta.');
  return data as unknown as Cuenta & { reportes: string[] };
}

/** A quién se le cobró la última vez en esa obra, para no escribirlo de nuevo. */
export function sugerirCliente(cuentas: Cuenta[], f: FiltrosGeneral, contratista: string | null) {
  const ultima = cuentas.find((c) => (c.obra_id ?? '') === f.obra && (f.obra !== '' || c.equipo_id === f.equipo));
  return { cobrar_a: ultima?.cobrar_a ?? contratista ?? '', nit: ultima?.nit ?? '' };
}

export const alcanceDe = (c: Pick<Cuenta, 'obra' | 'equipo'>) =>
  [c.obra && `Obra ${c.obra.nombre}`, c.equipo && `${c.equipo.codigo} ${c.equipo.tipo}`].filter(Boolean).join(' · ');

export const periodoDe = (c: Pick<Cuenta, 'desde' | 'hasta'>) => `Del ${fechaCorta(c.desde)} al ${fechaCorta(c.hasta)}`;

/** Las hojas de la cuenta: las mismas en pantalla, en el Excel y en el PDF. */
export function hojasCuenta(c: Cuenta): HojaGeneral[] {
  const cuenta: Bloque = {
    columnas: [
      { titulo: 'Concepto', ancho: 50 },
      { titulo: 'Cantidad', formato: 'numero' },
      { titulo: 'Unidad', ancho: 10 },
      { titulo: 'Valor unitario', ancho: 15, formato: 'pesos' },
      { titulo: 'Valor', ancho: 16, formato: 'pesos' },
    ],
    filas: c.renglones.map((r) => [r.descripcion, r.cantidad, r.unidad, r.valor_unitario, r.valor]),
    totales: [['Total a pagar', null, '', null, Number(c.total)]],
  };
  const bloques = [cuenta];
  if (c.combustible.tanqueos > 0)
    bloques.push({
      titulo: 'Combustible del periodo (solo informativo, no suma ni descuenta)',
      columnas: [
        { titulo: 'Concepto', ancho: 50 },
        { titulo: 'Tanqueos' },
        { titulo: 'Galones', formato: 'numero' },
        { titulo: 'Valor total', ancho: 15, formato: 'pesos' },
        { titulo: 'Pagado por H&N', ancho: 16, formato: 'pesos' },
      ],
      filas: [[c.combustible.sin_marcar > 0 ? `Combustible (falta marcar quién pagó ${c.combustible.sin_marcar})` : 'Combustible', c.combustible.tanqueos, c.combustible.galones, c.combustible.valor, c.combustible.pagado_hyn]],
    });
  const hojas: HojaGeneral[] = [{ nombre: 'Cuenta', bloques }];

  const detalle = c.renglones.filter((r) => r.detalle.length > 0).map((r): Bloque => ({
    titulo: r.descripcion,
    columnas: r.tipo === 'horas'
      ? [{ titulo: 'Fecha', ancho: 50 }, { titulo: 'Recibo' }, { titulo: 'Lectura inicial', formato: 'numero' }, { titulo: 'Lectura final', formato: 'numero' }, { titulo: 'Horas', formato: 'numero' }, { titulo: 'Standby' }]
      : [{ titulo: 'Fecha', ancho: 50 }, { titulo: 'Recibo' }, { titulo: 'Material', ancho: 24 }, { titulo: 'm³', formato: 'numero' }, { titulo: 'Viajes' }],
    filas: r.detalle.map((d): Celda[] => r.tipo === 'horas'
      ? [fechaCorta(d.fecha), textoRecibo('control', d), d.inicial ?? null, d.final ?? null, d.cantidad, d.standby ? 'Sí' : '']
      : [fechaCorta(d.fecha), textoRecibo('viaje', d), d.material ?? '—', d.m3 ?? null, d.cantidad]),
    totales: [r.tipo === 'horas' ? ['Total', '', null, null, r.cantidad, ''] : ['Total', '', '', null, r.cantidad]],
  }));
  if (detalle.length > 0) hojas.push({ nombre: 'Detalle', bloques: detalle });
  return hojas;
}
