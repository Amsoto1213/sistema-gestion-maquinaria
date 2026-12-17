import { z } from 'zod';
import type { Database } from '../../lib/database.types';
import { supabase } from '../../lib/supabase';
import { leerPesos } from '../catalogos/catalogos';

export type EstadoManual = 'operativo' | 'varado' | 'mantenimiento' | 'fuera_servicio';
export type Unidad = Database['public']['Enums']['unidad_lectura'];

export const ESTADOS_MANUALES: { valor: EstadoManual; etiqueta: string }[] = [
  { valor: 'operativo', etiqueta: 'Operativo' },
  { valor: 'varado', etiqueta: 'Varado' },
  { valor: 'mantenimiento', etiqueta: 'En mantenimiento' },
  { valor: 'fuera_servicio', etiqueta: 'Fuera de servicio' },
];

export const ETIQUETA_UNIDAD: Record<Unidad, string> = { h: 'Horas (horómetro)', km: 'Kilómetros', ninguna: 'Sin medidor' };

export type TipoEquipo = { codigo: string; nombre: string; clase: 'mayor' | 'menor'; unidad: Unidad; prefijo: string | null };

export type Equipo = {
  id: string;
  codigo: string;
  tipo: string;
  tipoNombre: string;
  clase: 'mayor' | 'menor';
  unidad: Unidad;
  marca: string | null;
  linea: string | null;
  placa: string | null;
  modeloAnio: number | null;
  motor: string | null;
  serie: string | null;
  estado: Database['public']['Enums']['estado_equipo'];
  estadoManual: EstadoManual;
  lecturaBase: number | null;
  notas: string | null;
  activo: boolean;
  obraId: string | null;
  obra: string | null;
  operador: string | null;
  tarifa: number | null;
};

export async function traerTipos(): Promise<TipoEquipo[]> {
  const { data, error } = await supabase
    .from('tipos_equipo')
    .select('codigo, nombre, clase, unidad, prefijo_codigo')
    .order('clase')
    .order('nombre');
  if (error) throw error;
  return data.map((t) => ({ codigo: t.codigo, nombre: t.nombre, clase: t.clase, unidad: t.unidad, prefijo: t.prefijo_codigo }));
}

/** Todos los equipos con su obra, su operador vigente y su valor hora. */
export async function traerEquipos(): Promise<Equipo[]> {
  const [equipos, ubicaciones, asignaciones] = await Promise.all([
    supabase
      .from('equipos')
      .select(
        'id, codigo, tipo, unidad, marca, linea, placa, modelo_anio, motor, serie, estado, estado_manual, lectura_base, notas, activo, ' +
          'tipo_eq:tipos_equipo(nombre, clase), tarifa:tarifas_equipo(tarifa_hora)',
      )
      .order('codigo'),
    supabase.from('ubicaciones_equipo').select('equipo_id, obra_id, obra:obras(nombre)').is('hasta', null),
    supabase.from('asignaciones').select('equipo_id, perfil:perfiles!asignaciones_perfil_id_fkey(nombre)').is('hasta', null).not('equipo_id', 'is', null),
  ]);
  if (equipos.error) throw equipos.error;
  if (ubicaciones.error) throw ubicaciones.error;
  if (asignaciones.error) throw asignaciones.error;
  const ubicacion = new Map(ubicaciones.data.map((u) => [u.equipo_id, u]));
  const operador = new Map(asignaciones.data.map((a) => [a.equipo_id, a.perfil?.nombre ?? null]));
  type Fila = {
    id: string; codigo: string; tipo: string; unidad: Unidad; marca: string | null; linea: string | null;
    placa: string | null; modelo_anio: number | null; motor: string | null; serie: string | null;
    estado: Equipo['estado']; estado_manual: EstadoManual; lectura_base: number | null;
    notas: string | null; activo: boolean; tipo_eq: { nombre: string; clase: 'mayor' | 'menor' } | null;
    tarifa: { tarifa_hora: number } | null;
  };
  return (equipos.data as unknown as Fila[]).map((e) => {
    const u = ubicacion.get(e.id);
    return {
      id: e.id,
      codigo: e.codigo,
      tipo: e.tipo,
      tipoNombre: e.tipo_eq?.nombre ?? e.tipo,
      clase: e.tipo_eq?.clase ?? 'mayor',
      unidad: e.unidad,
      marca: e.marca,
      linea: e.linea,
      placa: e.placa,
      modeloAnio: e.modelo_anio,
      motor: e.motor,
      serie: e.serie,
      estado: e.estado,
      estadoManual: e.estado_manual,
      lecturaBase: e.lectura_base,
      notas: e.notas,
      activo: e.activo,
      obraId: u?.obra_id ?? null,
      obra: u?.obra?.nombre ?? null,
      operador: operador.get(e.id) ?? null,
      tarifa: e.tarifa?.tarifa_hora ?? null,
    };
  });
}

function sinTildes(texto: string) {
  return texto.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
}

export type FiltroEquipos = { texto: string; tipo: string; obra: string; verInactivos: boolean };

/** Búsqueda por código, placa, marca, serie, tipo, obra u operador. obra = 'sin' busca los que no tienen obra. */
export function filtrarEquipos(equipos: Equipo[], f: FiltroEquipos) {
  const q = sinTildes(f.texto.trim().toLowerCase());
  return equipos.filter((e) => {
    if (!f.verInactivos && !e.activo) return false;
    if (f.tipo && e.tipo !== f.tipo) return false;
    if (f.obra === 'sin' ? e.obraId !== null : f.obra && e.obraId !== f.obra) return false;
    if (!q) return true;
    const donde = [e.codigo, e.placa, e.marca, e.linea, e.serie, e.tipoNombre, e.obra, e.operador].filter(Boolean).join(' ');
    return sinTildes(donde.toLowerCase()).includes(q);
  });
}

/** Siguiente código libre del prefijo (RAN-03, EXC-05…) entre los equipos cargados. */
export function proponerCodigo(prefijo: string | null, codigos: string[]): string {
  if (!prefijo) return '';
  const patron = new RegExp(`^${prefijo}-(\\d+)$`);
  const mayor = codigos.reduce((max, c) => {
    const m = patron.exec(c);
    return m ? Math.max(max, Number(m[1])) : max;
  }, 0);
  return `${prefijo}-${String(mayor + 1).padStart(2, '0')}`;
}

const textoOpcional = (max: number) =>
  z
    .string()
    .trim()
    .max(max, `Máximo ${max} letras.`)
    .transform((v) => v || null);

const numeroOpcional = (mensaje: string, entero = false) =>
  z
    .string()
    .trim()
    .transform((v, ctx) => {
      if (!v) return null;
      const n = Number(v.replace(/\./g, '').replace(',', '.'));
      if (!Number.isFinite(n) || n < 0 || (entero && !Number.isInteger(n))) {
        ctx.addIssue({ code: 'custom', message: mensaje });
        return z.NEVER;
      }
      return n;
    });

/** Lo que escribe la administradora en la ficha del equipo, validado como lo pide el servidor. */
export const esquemaEquipo = z.object({
  codigo: z
    .string()
    .trim()
    .toUpperCase()
    .regex(/^[A-Z]{2,4}-[0-9]{1,3}$/, 'El código va como EXC-01: de 2 a 4 letras, guion y número.'),
  tipo: z.string().min(1, 'Escoja el tipo de equipo.'),
  unidad: z.enum(['h', 'km', 'ninguna']),
  marca: textoOpcional(60),
  linea: textoOpcional(60),
  placa: textoOpcional(20).transform((v) => v?.toUpperCase() ?? null),
  modelo_anio: numeroOpcional('Revise el año del modelo.', true).refine(
    (v) => v === null || (v >= 1950 && v <= 2100),
    'Revise el año del modelo.',
  ),
  motor: textoOpcional(60),
  serie: textoOpcional(60),
  lectura_base: numeroOpcional('Revise la lectura inicial.'),
  estado_manual: z.enum(['operativo', 'varado', 'mantenimiento', 'fuera_servicio']),
  obra_id: z.string(),
  tarifa_hora: z.string().refine((v) => v.trim() === '' || leerPesos(v) !== null, 'Escriba el valor hora en pesos, sin decimales.'),
  notas: textoOpcional(500),
});

export type FormEquipo = z.input<typeof esquemaEquipo>;

export function formVacio(): FormEquipo {
  return {
    codigo: '', tipo: '', unidad: 'h', marca: '', linea: '', placa: '', modelo_anio: '', motor: '', serie: '',
    lectura_base: '', estado_manual: 'operativo', obra_id: '', tarifa_hora: '', notas: '',
  };
}

export function formDesde(e: Equipo): FormEquipo {
  return {
    codigo: e.codigo,
    tipo: e.tipo,
    unidad: e.unidad,
    marca: e.marca ?? '',
    linea: e.linea ?? '',
    placa: e.placa ?? '',
    modelo_anio: e.modeloAnio?.toString() ?? '',
    motor: e.motor ?? '',
    serie: e.serie ?? '',
    lectura_base: e.lecturaBase?.toString() ?? '',
    estado_manual: e.estadoManual,
    obra_id: e.obraId ?? '',
    tarifa_hora: e.tarifa !== null ? String(e.tarifa) : '',
    notas: e.notas ?? '',
  };
}

/** Valida y arma lo que recibe guardar_equipo. Devuelve el primer error en palabras. */
export function armarEquipo(f: FormEquipo, id?: string): { ok: true; datos: Record<string, unknown> } | { ok: false; error: string } {
  const r = esquemaEquipo.safeParse(f);
  if (!r.success) return { ok: false, error: r.error.issues[0]?.message ?? 'Revise los datos.' };
  const { tarifa_hora, obra_id, ...resto } = r.data;
  const tarifa = tarifa_hora.trim() === '' ? '' : String(leerPesos(tarifa_hora));
  return { ok: true, datos: { ...(id ? { id } : {}), ...resto, tarifa_hora: tarifa, ...(obra_id ? { obra_id } : {}) } };
}

function mensajeServidor(e: unknown): Error {
  const m = (e as { message?: string })?.message;
  return new Error(m && !m.startsWith('new row') ? m : 'No se pudo guardar el equipo.');
}

export async function guardarEquipo(datos: Record<string, unknown>) {
  const { data, error } = await supabase.rpc('guardar_equipo', { p: datos as never });
  if (error) throw mensajeServidor(error);
  return data;
}

/** Desactivar no borra: la máquina sale de su obra y su operador queda libre. */
export async function cambiarActivo(e: Equipo, activo: boolean) {
  const { error } = await supabase.rpc('guardar_equipo', {
    p: { id: e.id, codigo: e.codigo, tipo: e.tipo, unidad: e.unidad, marca: e.marca, linea: e.linea, placa: e.placa,
         modelo_anio: e.modeloAnio, motor: e.motor, serie: e.serie, lectura_base: e.lecturaBase,
         estado_manual: e.estadoManual, notas: e.notas, activo },
  });
  if (error) throw mensajeServidor(error);
}
