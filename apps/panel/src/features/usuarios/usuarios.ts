import { supabase } from '../../lib/supabase';
import type { Database } from '../../lib/database.types';

export type Rol = Database['public']['Enums']['rol_usuario'];

export const ETIQUETA_ROL: Record<Rol, string> = {
  admin: 'Administradora',
  operador: 'Operador',
  volquetero: 'Conductor (volqueta, camión, camioneta, motocarro)',
  combustible: 'Encargado de combustible',
  mecanico: 'Mecánico',
};

/** Roles que trabajan en una obra sin máquina: la obra se escoge al crearlos. */
export const ROLES_CON_OBRA: Rol[] = ['combustible', 'mecanico'];

export type Persona = {
  id: string;
  usuario: string;
  nombre: string;
  cedula: string | null;
  telefono: string | null;
  rol: Rol;
  activo: boolean;
  obra: string | null;
  equipo: string | null;
  /** HU-31: máquinas que puede tanquear (vigentes o por empezar). */
  permisos: PermisoTanqueo[];
};

export type PermisoTanqueo = { id: string; equipoId: string; equipo: string; hasta: string | null };

/** Todas las personas con su asignación vigente (la administradora las ve por RLS). */
export async function traerPersonas(): Promise<Persona[]> {
  const [perfiles, asignaciones, permisos] = await Promise.all([
    supabase.from('perfiles').select('id, usuario, nombre, cedula, telefono, rol, activo').order('nombre'),
    supabase
      .from('asignaciones')
      .select('perfil_id, obra:obras(nombre), equipo:equipos(codigo)')
      .is('hasta', null),
    supabase
      .from('permisos_tanqueo')
      .select('id, perfil_id, equipo_id, hasta, equipo:equipos(codigo)')
      .not('equipo_id', 'is', null)
      .or(`hasta.is.null,hasta.gt.${new Date().toISOString()}`),
  ]);
  if (perfiles.error) throw perfiles.error;
  if (asignaciones.error) throw asignaciones.error;
  if (permisos.error) throw permisos.error;
  const vigente = new Map(asignaciones.data.map((a) => [a.perfil_id, a]));
  const porPersona = new Map<string, PermisoTanqueo[]>();
  for (const pt of permisos.data) {
    const lista = porPersona.get(pt.perfil_id) ?? [];
    if (!pt.equipo_id) continue;
    lista.push({ id: pt.id, equipoId: pt.equipo_id, equipo: pt.equipo?.codigo ?? '', hasta: pt.hasta });
    porPersona.set(pt.perfil_id, lista);
  }
  return perfiles.data.map((p) => {
    const a = vigente.get(p.id);
    const lista = (porPersona.get(p.id) ?? []).sort((x, y) => x.equipo.localeCompare(y.equipo));
    return { ...p, obra: a?.obra?.nombre ?? null, equipo: a?.equipo?.codigo ?? null, permisos: lista };
  });
}

function sinTildes(texto: string) {
  return texto.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
}

/** Búsqueda por nombre, usuario, cédula, máquina u obra, sin importar tildes ni mayúsculas. */
export function filtrarPersonas(personas: Persona[], texto: string, rol: Rol | '', verInactivas: boolean) {
  const q = sinTildes(texto.trim().toLowerCase());
  return personas.filter((p) => {
    if (!verInactivas && !p.activo) return false;
    if (rol && p.rol !== rol) return false;
    if (!q) return true;
    const donde = [p.nombre, p.usuario, p.cedula, p.equipo, p.obra].filter(Boolean).join(' ').toLowerCase();
    return sinTildes(donde).includes(q);
  });
}

/** Lo que el permiso de tanqueo necesita de una máquina. */
export type MaquinaPermiso = { id: string; codigo: string; tipoNombre: string; placa: string | null; obra: string | null; activo: boolean };

/** HU-31: máquinas activas que aún no tiene autorizadas, buscando por código, tipo, placa u obra. */
export function maquinasParaPermiso(equipos: MaquinaPermiso[], permisos: PermisoTanqueo[], texto: string) {
  const ya = new Set(permisos.map((x) => x.equipoId));
  const q = sinTildes(texto.trim().toLowerCase());
  return equipos.filter((e) => {
    if (!e.activo || ya.has(e.id)) return false;
    if (!q) return true;
    const donde = [e.codigo, e.tipoNombre, e.placa, e.obra ?? 'sin obra fija'].filter(Boolean).join(' ').toLowerCase();
    return sinTildes(donde).includes(q);
  });
}

/** "Gabriel Reyes Pérez" → "gabriel.reyes": nombre y primer apellido, como los crea el importador. */
export function sugerirUsuario(nombre: string): string {
  const partes = sinTildes(nombre.toLowerCase())
    .replace(/ñ/g, 'n')
    .replace(/[^a-z0-9 ]/g, ' ')
    .split(/\s+/)
    .filter(Boolean);
  return partes.slice(0, 2).join('.').slice(0, 30);
}

export type NuevaPersona = {
  usuario: string;
  nombre: string;
  cedula: string;
  telefono: string;
  rol: Rol;
  obra_id: string;
  clave: string;
};

type RespuestaClave = { perfil_id: string; usuario: string; clave: string; aviso?: string | null };

/** El mensaje que devuelve la función (ya en palabras para la administradora). */
async function llamar<T>(cuerpo: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.functions.invoke<T>('usuarios', { body: cuerpo });
  if (error) {
    const respuesta = (error as { context?: Response }).context;
    let mensaje = 'No se pudo hacer el cambio. Revise la conexión.';
    try {
      const j = (await respuesta?.json()) as { error?: string } | undefined;
      if (j?.error) mensaje = j.error;
    } catch {
      /* sin cuerpo: mensaje genérico */
    }
    throw new Error(mensaje);
  }
  return data as T;
}

export function crearPersona(p: NuevaPersona) {
  return llamar<RespuestaClave>({ accion: 'crear', ...p });
}

export function ponerClaveNueva(perfilId: string, clave: string) {
  return llamar<RespuestaClave>({ accion: 'nueva_clave', perfil_id: perfilId, clave });
}

export function cambiarAcceso(perfilId: string, activar: boolean) {
  return llamar<{ activo: boolean }>({ accion: activar ? 'activar' : 'desactivar', perfil_id: perfilId });
}

/** Nombre, cédula, teléfono y rol van directo a perfiles (RLS: solo la administradora). */
export async function guardarDatos(
  perfilId: string,
  datos: { nombre: string; cedula: string; telefono: string; rol: Rol },
) {
  const nombre = datos.nombre.trim();
  if (!nombre) throw new Error('Falta el nombre.');
  const { error } = await supabase
    .from('perfiles')
    .update({
      nombre,
      cedula: datos.cedula.trim() || null,
      telefono: datos.telefono.trim() || null,
      rol: datos.rol,
    })
    .eq('id', perfilId);
  if (error) {
    if (error.code === '23505') throw new Error('Esa cédula ya es de otra persona.');
    throw error;
  }
}

/** "2027-01-31" → fin de ese día en Colombia, como instante. Vacío = sin fecha de fin. */
export function finDelDia(fecha: string): string | null {
  if (!fecha) return null;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(fecha)) throw new Error('Fecha inválida.');
  return `${fecha}T23:59:59-05:00`;
}

/** HU-31: desde ahora puede tanquear esas máquinas, hasta el fin del día escogido (o sin fin). */
export async function darPermisoTanqueo(perfilId: string, equipoIds: string[], hastaFecha: string) {
  if (equipoIds.length === 0) throw new Error('Escoja al menos una máquina.');
  const hasta = finDelDia(hastaFecha);
  if (hasta && new Date(hasta) <= new Date()) throw new Error('La fecha de fin ya pasó.');
  const { error } = await supabase
    .from('permisos_tanqueo')
    .insert(equipoIds.map((equipo_id) => ({ perfil_id: perfilId, equipo_id, hasta })));
  if (error) {
    if (error.code === '23P01') throw new Error('Ya tiene permiso para una de esas máquinas.');
    throw error;
  }
}

/** Cierra el permiso desde ahora; los tanqueos que ya hizo se quedan. */
export async function quitarPermisoTanqueo(permisoId: string) {
  const { error } = await supabase
    .from('permisos_tanqueo')
    .update({ hasta: new Date().toISOString() })
    .eq('id', permisoId);
  if (error) throw error;
}
