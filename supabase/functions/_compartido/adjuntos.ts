// Reglas puras de los adjuntos (fotos, firmas): validación y ruta del archivo.
// Sin red ni Supabase, para probarlas con `deno test`.

export const ENTIDADES = [
  'preoperacional',
  'preoperacional_item',
  'reporte_diario',
  'tanqueo',
  'viaje_material',
  'firma_perfil',
  'novedad',
] as const;
export type Entidad = (typeof ENTIDADES)[number];

export const CATEGORIAS = ['foto', 'firma', 'adjunto'] as const;
export type Categoria = (typeof CATEGORIAS)[number];

/** Tipos aceptados y su extensión. El celular manda JPEG (fotos) y PNG (firmas). */
export const MIMES: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

/**
 * Tope técnico, no de negocio: el celular comprime a < 500 KB, pero una foto
 * un poco más grande no se rechaza (CLAUDE.md, regla 3). Por encima de esto
 * algo anda mal en el cliente.
 */
export const MAX_BYTES = 3 * 1024 * 1024;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type Solicitud = {
  entidad: Entidad;
  entidadClientId: string;
  categoria: Categoria;
  orden: number;
  mime: string;
  bytes: number;
};

export type Validacion = { ok: true; solicitud: Solicitud } | { ok: false; error: string };

export function validarSolicitud(campos: {
  entidad: string | null;
  entidadClientId: string | null;
  categoria: string | null;
  orden: string | null;
  mime: string | null;
  bytes: number;
}): Validacion {
  const entidad = campos.entidad as Entidad;
  if (!ENTIDADES.includes(entidad)) return { ok: false, error: 'entidad inválida' };
  if (!campos.entidadClientId || !UUID.test(campos.entidadClientId)) {
    return { ok: false, error: 'entidad_client_id debe ser un UUID' };
  }
  const categoria = campos.categoria as Categoria;
  if (!CATEGORIAS.includes(categoria)) return { ok: false, error: 'categoría inválida' };
  const orden = campos.orden === null || campos.orden === '' ? 1 : Number(campos.orden);
  if (!Number.isInteger(orden) || orden < 1 || orden > 20) return { ok: false, error: 'orden debe ser de 1 a 20' };
  const mime = (campos.mime ?? '').toLowerCase();
  if (!MIMES[mime]) return { ok: false, error: `tipo de archivo no aceptado: ${mime || 'vacío'}` };
  if (campos.bytes <= 0) return { ok: false, error: 'archivo vacío' };
  if (campos.bytes > MAX_BYTES) return { ok: false, error: 'archivo demasiado grande' };
  return {
    ok: true,
    solicitud: { entidad, entidadClientId: campos.entidadClientId.toLowerCase(), categoria, orden, mime, bytes: campos.bytes },
  };
}

/** Año y mes en Colombia (UTC-5, sin horario de verano). */
export function anioMesColombia(instante: Date): { anio: string; mes: string } {
  const c = new Date(instante.getTime() - 5 * 3600_000);
  return { anio: String(c.getUTCFullYear()), mes: String(c.getUTCMonth() + 1).padStart(2, '0') };
}

/**
 * Carpeta año / mes / código de equipo (HU-27). El nombre lleva el client_id:
 * un reintento reemplaza el mismo archivo, no lo duplica.
 */
export function rutaArchivo(s: Solicitud, codigoEquipo: string | null, instante: Date): string {
  const { anio, mes } = anioMesColombia(instante);
  const carpeta = s.entidad === 'firma_perfil' ? 'firmas' : (codigoEquipo ?? 'sin-equipo').replace(/[^A-Za-z0-9-]/g, '_');
  return `${anio}/${mes}/${carpeta}/${s.entidad}_${s.entidadClientId}_${s.categoria}${s.orden}.${MIMES[s.mime]}`;
}
