import { supabase } from '../../lib/supabase';
import type { Database } from '../../lib/database.types';
import type { Celda, Hoja } from '../reportes/excel';

export type ModoSemana = Database['public']['Enums']['modo_semana'];
export type Formato = 'texto' | 'numero' | 'decimal' | 'pesos' | 'porcentaje' | 'fecha' | 'alerta' | 'detalle';
/** formato "detalle": el valor es una lista de filas con sus propias `columnas` (p. ej. las máquinas de una obra). */
export type Columna = { campo: string; titulo: string; formato: Formato; total?: boolean; columnas?: Columna[] };
export type Resumen = { clave: string; nombre: string; descripcion: string | null; columnas: Columna[]; activo: boolean; orden: number };
export type Fila = Record<string, unknown>;
export type Preferencia = { modo: ModoSemana; diaInicio: number };

export const DIAS = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

export async function traerResumenes(): Promise<Resumen[]> {
  const { data, error } = await supabase.from('resumenes').select('clave, nombre, descripcion, columnas, activo, orden').order('orden');
  if (error) throw error;
  return data.map((r) => ({ ...r, columnas: (r.columnas ?? []) as unknown as Columna[] }));
}

/** Activar u ocultar es editar la fila; ordenar, cambiar `orden`. */
export async function guardarCatalogo(cambios: { clave: string; activo: boolean; orden: number }[]) {
  for (const c of cambios) {
    const { error } = await supabase.from('resumenes').update({ activo: c.activo, orden: c.orden }).eq('clave', c.clave);
    if (error) throw new Error('No se pudo guardar el orden de los resúmenes.');
  }
}

/** Sube o baja un resumen un puesto y renumera 1..n. */
export function mover(lista: Resumen[], clave: string, paso: -1 | 1): Resumen[] {
  const i = lista.findIndex((r) => r.clave === clave);
  const j = i + paso;
  if (i < 0 || j < 0 || j >= lista.length) return lista;
  const copia = [...lista];
  [copia[i], copia[j]] = [copia[j], copia[i]];
  return copia.map((r, k) => ({ ...r, orden: k + 1 }));
}

export async function traerPreferencia(): Promise<Preferencia> {
  const { data, error } = await supabase.from('preferencias_tablero').select('modo_semana, dia_inicio').maybeSingle();
  if (error) throw error;
  return { modo: data?.modo_semana ?? 'calendario', diaInicio: data?.dia_inicio ?? 1 };
}

export async function guardarPreferencia(perfilId: string, p: Preferencia) {
  const { error } = await supabase
    .from('preferencias_tablero')
    .upsert({ perfil_id: perfilId, modo_semana: p.modo, dia_inicio: p.diaInicio }, { onConflict: 'perfil_id' });
  if (error) throw new Error('No se pudo guardar el corte de la semana.');
}

/** null: el resumen todavía no tiene función (llega en un sprint siguiente). */
export async function ejecutarResumen(clave: string, desde: string, hasta: string, diaInicio: number): Promise<Fila[] | null> {
  const { data, error } = await supabase.rpc('ejecutar_resumen', { p_clave: clave, p_desde: desde, p_hasta: hasta, p_dia_inicio: diaInicio });
  if (error) throw new Error(error.message || 'No se pudo calcular el resumen.');
  return (data as unknown as Fila[] | null) ?? null;
}

// Fechas: AAAA-MM-DD, sin horas, para no cruzar zonas horarias -------------------------
const aFecha = (s: string) => new Date(`${s}T00:00:00Z`);
const aTexto = (d: Date) => d.toISOString().slice(0, 10);
export function sumarDias(s: string, n: number) {
  const d = aFecha(s);
  d.setUTCDate(d.getUTCDate() + n);
  return aTexto(d);
}

/** Igual que inicio_semana() en SQL: el día de inicio (1 = lunes … 7 = domingo) de la semana de `fecha`. */
export function inicioSemana(fecha: string, diaInicio: number) {
  const isodow = ((aFecha(fecha).getUTCDay() + 6) % 7) + 1;
  return sumarDias(fecha, -((isodow - diaInicio + 7) % 7));
}

/** Semana que contiene `ancla` según la preferencia (calendario = lunes a domingo). */
export function semanaDe(ancla: string, p: Preferencia) {
  const dia = p.modo === 'calendario' ? 1 : p.diaInicio;
  const desde = inicioSemana(ancla, dia);
  return { desde, hasta: sumarDias(desde, 6) };
}

const fechaCorta = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', timeZone: 'UTC' });
export const textoPeriodo = (desde: string, hasta: string) => `${fechaCorta.format(aFecha(desde))} – ${fechaCorta.format(aFecha(hasta))}`;

// Celdas -------------------------------------------------------------------------
const entero = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 });
const decimal = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 2 });
const fechaHora = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone: 'America/Bogota' });

export function formatear(valor: unknown, formato: Formato): string {
  if (valor === null || valor === undefined || valor === '') return formato === 'alerta' ? '' : '—';
  switch (formato) {
    case 'numero':
      return entero.format(Number(valor));
    case 'decimal':
      return decimal.format(Number(valor));
    case 'pesos':
      return `$${entero.format(Number(valor))}`;
    case 'porcentaje':
      return `${decimal.format(Math.round(Number(valor) * 1000) / 10)} %`;
    case 'fecha':
      return fechaHora.format(new Date(String(valor)));
    case 'alerta':
      return valor === true ? 'Sí' : '';
    default:
      return String(valor);
  }
}

/** Suma de las columnas marcadas con total: son los KPI de la tarjeta. */
export function totalesResumen(columnas: Columna[], filas: Fila[]) {
  return columnas
    .filter((c) => c.total)
    .map((c) => ({ ...c, valor: filas.reduce((s, f) => s + (Number(f[c.campo]) || 0), 0) }));
}

/** Columnas de la tabla principal (sin las de detalle) y la de detalle, si hay. */
export function partirColumnas(columnas: Columna[]) {
  return { visibles: columnas.filter((c) => c.formato !== 'detalle'), detalle: columnas.find((c) => c.formato === 'detalle' && c.columnas?.length) };
}

export const filasDetalle = (f: Fila, detalle: Columna): Fila[] => (Array.isArray(f[detalle.campo]) ? (f[detalle.campo] as Fila[]) : []);

export function filasExcel(columnas: Columna[], filas: Fila[]): Celda[][] {
  return filas.map((f) =>
    columnas.map((c) => {
      const v = f[c.campo];
      if (v === null || v === undefined) return null;
      if (['numero', 'decimal', 'pesos', 'porcentaje'].includes(c.formato)) return Number(v);
      if (c.formato === 'alerta') return v === true ? 'Sí' : '';
      if (c.formato === 'fecha') return formatear(v, 'fecha');
      return String(v);
    }),
  );
}

const anchoDe = (c: Columna) => ({ titulo: c.titulo, ancho: Math.max(10, c.titulo.length + 2) });

/** Hoja principal y, si el resumen tiene detalle, una hoja más con una fila por elemento,
 *  encabezada por la primera columna de la fila madre (la obra en R1). */
export function hojasExcel(nombre: string, columnas: Columna[], filas: Fila[]): Hoja[] {
  const { visibles, detalle } = partirColumnas(columnas);
  const hojas: Hoja[] = [{ nombre: nombre.slice(0, 30), columnas: visibles.map(anchoDe), filas: filasExcel(visibles, filas) }];
  if (detalle?.columnas) {
    const madre = visibles[0];
    const sub = detalle.columnas;
    hojas.push({
      nombre: detalle.titulo.slice(0, 30),
      columnas: [...(madre ? [anchoDe(madre)] : []), ...sub.map(anchoDe)],
      filas: filas.flatMap((f) => {
        const celdaMadre = madre ? filasExcel([madre], [f])[0] : [];
        return filasExcel(sub, filasDetalle(f, detalle)).map((fila) => [...celdaMadre, ...fila]);
      }),
    });
  }
  return hojas;
}
