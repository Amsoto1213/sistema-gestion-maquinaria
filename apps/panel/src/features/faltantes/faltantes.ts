import { supabase } from '../../lib/supabase';
import type { Opcion } from '../reportes/consulta';

/** Días hacia atrás en que se buscan controles que faltan. */
export const DIAS_ATRAS = 15;

export type Faltante = { fecha: string; equipo_id: string; equipo: string; operador: string };
export type Contexto = {
  operador_id: string | null;
  obra_id: string | null;
  unidad: 'h' | 'km' | 'ninguna' | null;
  anterior: number | null;
  siguiente: { fecha: string; lectura_final: number } | null;
};

export const hoyColombia = (ahora = new Date()) => ahora.toLocaleDateString('en-CA', { timeZone: 'America/Bogota' });

export function restarDias(fecha: string, dias: number): string {
  const d = new Date(`${fecha}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - dias);
  return d.toISOString().slice(0, 10);
}

/** Null: la opción está apagada (parámetro controles_admin). El día más viejo va primero: así se llenan en orden. */
export async function traerFaltantes(): Promise<Faltante[] | null> {
  const hoy = hoyColombia();
  const { data, error } = await supabase.rpc('controles_faltantes', { p_desde: restarDias(hoy, DIAS_ATRAS), p_hasta: hoy });
  if (error) throw new Error(error.message || 'No se pudieron buscar los controles que faltan.');
  const lista = data as unknown as Faltante[] | null;
  return lista && [...lista].sort((a, b) => a.fecha.localeCompare(b.fecha) || a.equipo.localeCompare(b.equipo));
}

export async function traerContexto(equipo: string, fecha: string): Promise<Contexto> {
  const { data, error } = await supabase.rpc('contexto_control', { p_equipo: equipo, p_fecha: fecha });
  if (error) throw new Error(error.message || 'No se pudieron traer los datos de la máquina.');
  return data as unknown as Contexto;
}

/** Máquinas, operadores y obras activas, y las actividades del control diario. */
export async function traerListas() {
  const [equipos, operadores, obras, actividades] = await Promise.all([
    supabase.from('equipos').select('id, codigo, tipo').eq('activo', true).order('codigo'),
    supabase.from('perfiles').select('id, nombre').eq('rol', 'operador').eq('activo', true).order('nombre'),
    supabase.from('obras').select('id, nombre').eq('activa', true).order('nombre'),
    supabase.from('actividades').select('id, nombre').eq('activo', true).order('orden'),
  ]);
  for (const r of [equipos, operadores, obras, actividades]) if (r.error) throw r.error;
  const nombres = (l: { id: string | number; nombre: string }[] | null): Opcion[] => (l ?? []).map((x) => ({ id: String(x.id), etiqueta: x.nombre }));
  return {
    equipos: (equipos.data ?? []).map((e): Opcion => ({ id: e.id, etiqueta: `${e.codigo} · ${e.tipo}` })),
    operadores: nombres(operadores.data),
    obras: nombres(obras.data),
    actividades: nombres(actividades.data),
  };
}

export type FormControl = {
  fecha: string; equipo: string; operador: string; obra: string; lectura: string;
  standby: 'no' | 'si'; actividad: string; recibo: string; observaciones: string;
};

const leer = (t: string) => (/^\d+([.,]\d+)?$/.test(t.trim()) ? Number(t.trim().replace(',', '.')) : NaN);
const numero = (v: number) => Number(v).toLocaleString('es-CO', { maximumFractionDigits: 1 });

/** "Entre 1.200 y 1.216,5": lo que puede marcar el horómetro ese día. */
export function textoLecturas(c: Contexto): string {
  if (c.anterior !== null && c.siguiente) return `Entre ${numero(c.anterior)} y ${numero(c.siguiente.lectura_final)}`;
  if (c.anterior !== null) return `Anterior: ${numero(c.anterior)}`;
  return 'Es el primer control de esta máquina';
}

/** "Trabajado: 8 h", mientras escribe. */
export function textoTrabajado(lectura: string, c: Contexto): string | null {
  const v = leer(lectura);
  if (!Number.isFinite(v) || c.anterior === null || v < c.anterior) return null;
  return `Trabajado: ${numero(v - c.anterior)} ${c.unidad === 'km' ? 'km' : 'h'}`;
}

/** Listo para crear_control_admin, o el primer error en palabras. Los topes de lectura los pone el servidor. */
export function armarControl(f: FormControl, clientId: string): { ok: true; p: Record<string, string | number | boolean | null> } | { ok: false; error: string } {
  if (!f.fecha) return { ok: false, error: 'Escoja la fecha.' };
  if (!f.equipo) return { ok: false, error: 'Escoja la máquina.' };
  if (!f.operador) return { ok: false, error: 'Escoja el operador.' };
  const lectura = leer(f.lectura);
  if (!Number.isFinite(lectura)) return { ok: false, error: 'Escriba la lectura final, solo números.' };
  return {
    ok: true,
    p: {
      client_id: clientId, fecha: f.fecha, equipo_id: f.equipo, operador_id: f.operador, obra_id: f.obra || null,
      lectura_final: lectura, hubo_standby: f.standby === 'si', actividad_id: f.actividad ? Number(f.actividad) : null,
      recibo: f.recibo.trim() || null, observaciones: f.observaciones.trim() || null,
    },
  };
}

export async function crearControl(p: Record<string, string | number | boolean | null>): Promise<void> {
  const { error } = await supabase.rpc('crear_control_admin', { p });
  if (error) throw new Error(error.message || 'No se pudo guardar el control.');
}
