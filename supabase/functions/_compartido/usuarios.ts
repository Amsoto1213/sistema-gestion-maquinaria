// Reglas de la función `usuarios` (HU-02, HU-03): qué pide cada acción y la
// clave que se genera. Sin dependencias para probarlo con `deno test`.

export const ROLES = ['admin', 'operador', 'combustible', 'volquetero', 'mecanico'] as const;
export type Rol = (typeof ROLES)[number];

/** Roles que van a una obra sin máquina: la obra se escoge al crearlos. */
export const ROLES_CON_OBRA: readonly Rol[] = ['combustible', 'mecanico'];

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const USUARIO = /^[a-z0-9._-]{3,30}$/;

// Sin O, 0, I, l ni 1: la clave se dicta o se copia a mano en el celular.
const ALFABETO = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/** Clave legible de 8 caracteres, para entregarla en persona. */
export function generarClave(largo = 8): string {
  const azar = new Uint32Array(largo);
  crypto.getRandomValues(azar);
  let clave = '';
  for (const n of azar) clave += ALFABETO[n % ALFABETO.length];
  return clave;
}

/** Misma política que Auth (minimum_password_length = 6) y los scripts. */
export function validarClave(clave: string): string | null {
  if (clave.length < 6) return 'La clave debe tener al menos 6 caracteres.';
  if (clave.length > 72) return 'La clave es demasiado larga.';
  if (/\s/.test(clave)) return 'La clave no puede tener espacios.';
  return null;
}

export type Crear = {
  accion: 'crear';
  usuario: string;
  nombre: string;
  cedula: string | null;
  telefono: string | null;
  rol: Rol;
  obraId: string | null;
  clave: string | null;
};
export type SobrePersona = { accion: 'nueva_clave' | 'desactivar' | 'activar'; perfilId: string; clave: string | null };
export type Solicitud = Crear | SobrePersona;

type Resultado = { ok: true; solicitud: Solicitud } | { ok: false; error: string };

function texto(v: unknown): string | null {
  if (typeof v !== 'string') return null;
  const t = v.trim();
  return t === '' ? null : t;
}

function claveOpcional(v: unknown): { ok: true; clave: string | null } | { ok: false; error: string } {
  if (v === undefined || v === null || v === '') return { ok: true, clave: null };
  if (typeof v !== 'string') return { ok: false, error: 'Clave inválida.' };
  const error = validarClave(v);
  return error ? { ok: false, error } : { ok: true, clave: v };
}

/** Valida el cuerpo que manda el panel. Los mensajes se muestran tal cual a la administradora. */
export function validarSolicitud(cuerpo: unknown): Resultado {
  if (typeof cuerpo !== 'object' || cuerpo === null) return { ok: false, error: 'Solicitud vacía.' };
  const c = cuerpo as Record<string, unknown>;
  const clave = claveOpcional(c.clave);
  if (!clave.ok) return clave;

  if (c.accion === 'crear') {
    const usuario = texto(c.usuario)?.toLowerCase() ?? '';
    if (!USUARIO.test(usuario)) {
      return { ok: false, error: 'El usuario lleva de 3 a 30 letras minúsculas, números, punto, guion o guion bajo, sin espacios.' };
    }
    const nombre = texto(c.nombre);
    if (!nombre) return { ok: false, error: 'Falta el nombre.' };
    const rol = c.rol as Rol;
    if (!ROLES.includes(rol)) return { ok: false, error: 'Escoja el rol.' };
    const obraId = texto(c.obra_id);
    if (obraId && !UUID.test(obraId)) return { ok: false, error: 'Obra inválida.' };
    if (ROLES_CON_OBRA.includes(rol) && !obraId) return { ok: false, error: 'Escoja la obra donde trabaja.' };
    return {
      ok: true,
      solicitud: {
        accion: 'crear',
        usuario,
        nombre,
        cedula: texto(c.cedula),
        telefono: texto(c.telefono),
        rol,
        obraId: ROLES_CON_OBRA.includes(rol) ? obraId : null,
        clave: clave.clave,
      },
    };
  }

  if (c.accion === 'nueva_clave' || c.accion === 'desactivar' || c.accion === 'activar') {
    const perfilId = texto(c.perfil_id);
    if (!perfilId || !UUID.test(perfilId)) return { ok: false, error: 'Persona inválida.' };
    return { ok: true, solicitud: { accion: c.accion, perfilId, clave: c.accion === 'nueva_clave' ? clave.clave : null } };
  }

  return { ok: false, error: 'Acción desconocida.' };
}
