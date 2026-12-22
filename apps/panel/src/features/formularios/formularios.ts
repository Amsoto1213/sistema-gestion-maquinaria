import { supabase } from '../../lib/supabase';

/** HU-33: ítems que la administradora agrega al control diario, al tanqueo y al viaje. */
export const FORMULARIOS = [
  { valor: 'control_diario', etiqueta: 'Control diario', base: 'Lectura final, actividad, standby y sus horas, novedades, recibo, firmas y observaciones' },
  { valor: 'tanqueo', etiqueta: 'Tanqueo', base: 'Lectura, combustible, galones, precio, valor, recibo, quién pagó, quién recibe, firmas y fotos' },
  { valor: 'viaje', etiqueta: 'Viaje de material', base: 'Material, cantera, m³, remisión, horas y puntos, quién recibe, firmas, fotos y observaciones' },
] as const;
export type Formulario = (typeof FORMULARIOS)[number]['valor'];

export const TIPOS_ITEM: Record<string, string> = {
  si_no: 'Sí o no',
  lista: 'Lista para escoger',
  numero: 'Número',
  texto: 'Texto',
};

export async function traerCampos() {
  const { data, error } = await supabase
    .from('campos_formulario')
    .select('id, formulario, etiqueta, tipo, opciones, obligatorio, llena, tipos_equipo, equipos, orden, activo, creado_en')
    .order('formulario')
    .order('orden')
    .order('creado_en');
  if (error) throw new Error('No se pudieron cargar los ítems de los formularios. Revise la conexión.');
  return data;
}

export type Campo = Awaited<ReturnType<typeof traerCampos>>[number];

/** La misma consulta en la página, el detalle y el Excel. */
export const consultaCampos = { queryKey: ['campos-formulario'], queryFn: traerCampos };

export async function traerTiposEquipo() {
  const { data, error } = await supabase.from('tipos_equipo').select('codigo, nombre').order('nombre');
  if (error) throw new Error('No se pudieron cargar los tipos de máquina. Revise la conexión.');
  return data;
}

export type DatosCampo = {
  etiqueta: string;
  tipo: string;
  /** Una opción por renglón. */
  opciones: string;
  obligatorio: boolean;
  llena: string;
  tiposEquipo: string[];
  /** Ids de máquinas concretas, además de las de esos tipos. */
  equipos: string[];
};

export const CAMPO_NUEVO: DatosCampo = {
  etiqueta: '', tipo: 'texto', opciones: '', obligatorio: false, llena: 'celular', tiposEquipo: [], equipos: [],
};

export function datosDeCampo(c: Campo): DatosCampo {
  return {
    etiqueta: c.etiqueta, tipo: c.tipo, opciones: c.opciones.join('\n'), obligatorio: c.obligatorio, llena: c.llena,
    tiposEquipo: c.tipos_equipo, equipos: c.equipos,
  };
}

const lineas = (t: string) => [...new Set(t.split('\n').map((x) => x.trim()).filter(Boolean))];

/** Revisa lo que escribió la administradora; null si está bien. */
export function errorCampo(d: DatosCampo): string | null {
  if (!d.etiqueta.trim()) return 'Escriba el nombre del ítem.';
  if (d.etiqueta.trim().length > 60) return 'El nombre es muy largo (máximo 60 letras).';
  if (d.tipo === 'lista' && lineas(d.opciones).length < 2) return 'Escriba al menos dos opciones, una por renglón.';
  return null;
}

/** Crea (sin id) o edita un ítem. activo=false lo quita del formulario; lo respondido se conserva. */
export async function guardarCampo(d: DatosCampo & { formulario: string; id?: string; activo?: boolean }) {
  const error = errorCampo(d);
  if (error) throw new Error(error);
  const { error: e } = await supabase.rpc('guardar_campo_formulario', {
    p: {
      ...(d.id ? { id: d.id } : {}),
      formulario: d.formulario,
      etiqueta: d.etiqueta.trim(),
      tipo: d.tipo,
      opciones: d.tipo === 'lista' ? lineas(d.opciones) : [],
      obligatorio: d.obligatorio,
      llena: d.llena,
      tipos_equipo: d.tiposEquipo,
      equipos: d.equipos,
      activo: d.activo ?? true,
    },
  });
  if (e) throw new Error(e.message || 'No se pudo guardar el ítem.');
}

/** Los ids con el de la posición `i` corrido un lugar; null si no se puede correr. */
export function mover(ids: string[], i: number, paso: 1 | -1): string[] | null {
  const j = i + paso;
  if (j < 0 || j >= ids.length) return null;
  const nuevos = [...ids];
  [nuevos[i], nuevos[j]] = [nuevos[j], nuevos[i]];
  return nuevos;
}

export async function ordenarCampos(ids: string[]) {
  const { error } = await supabase.rpc('ordenar_campos_formulario', { p_ids: ids });
  if (error) throw new Error(error.message || 'No se pudo cambiar el orden.');
}

// Respuestas de un reporte ------------------------------------------------------------

/** Lo que un reporte necesita para leer sus ítems. */
export type ConItems = { datos_extra?: unknown; capturado_en?: string; equipo?: { id?: string; tipo?: string } | null };

export function respuestasDe(r: ConItems): Record<string, unknown> {
  const x = r.datos_extra;
  return x !== null && typeof x === 'object' && !Array.isArray(x) ? (x as Record<string, unknown>) : {};
}

/** Sin tipos ni máquinas, sale en todas; si no, en las de esos tipos y en esas máquinas. */
const aplica = (c: Campo, r: ConItems) =>
  (c.tipos_equipo.length === 0 && c.equipos.length === 0) ||
  c.tipos_equipo.includes(r.equipo?.tipo ?? '') ||
  c.equipos.includes(r.equipo?.id ?? '');

/** Ítems que se muestran en un reporte: los vigentes que le aplican y los ya respondidos. */
export function camposDelReporte(campos: Campo[], formulario: Formulario, r: ConItems): Campo[] {
  const resp = respuestasDe(r);
  return campos.filter((c) => c.formulario === formulario && (c.id in resp || (c.activo && aplica(c, r))));
}

/** Obligatorio y vacío. Un reporte de antes de que existiera el ítem no debe nada. */
export function sinResponder(c: Campo, r: ConItems): boolean {
  return (
    c.activo && c.obligatorio && aplica(c, r) && !(c.id in respuestasDe(r)) &&
    r.capturado_en !== undefined && new Date(r.capturado_en) >= new Date(c.creado_en)
  );
}

/** La respuesta como la edita el formulario de corrección. */
export function textoEntrada(v: unknown): string {
  if (v === null || v === undefined) return '';
  if (typeof v === 'boolean') return v ? 'si' : 'no';
  return String(v);
}

/** Solo las respuestas que cambiaron, para corregir_reporte; null borra la respuesta. */
export function armarRespuestas(
  campos: Campo[],
  r: ConItems,
  editados: Record<string, string>,
): { ok: true; cambios: Record<string, unknown> } | { ok: false; error: string } {
  const resp = respuestasDe(r);
  const cambios: Record<string, unknown> = {};
  for (const c of campos) {
    if (!(c.id in editados)) continue;
    const texto = editados[c.id].trim();
    let nuevo: unknown = texto;
    if (texto === '') nuevo = null;
    else if (c.tipo === 'si_no') nuevo = texto === 'si';
    else if (c.tipo === 'numero') {
      if (!/^-?\d+([.,]\d+)?$/.test(texto)) return { ok: false, error: `Revise ${c.etiqueta}: solo números.` };
      nuevo = Number(texto.replace(',', '.'));
    }
    if ((resp[c.id] ?? null) !== nuevo) cambios[c.id] = nuevo;
  }
  return { ok: true, cambios };
}

/**
 * Columnas del Excel: una por ítem vigente del formulario, más los quitados que
 * tengan alguna respuesta en lo que se exporta.
 */
export function itemsParaExcel(campos: Campo[], formulario: Formulario, reportes: ConItems[]) {
  const usados = campos.filter(
    (c) => c.formulario === formulario && (c.activo || reportes.some((r) => c.id in respuestasDe(r))),
  );
  return {
    columnas: usados.map((c) => ({ titulo: c.etiqueta, ancho: Math.max(12, Math.min(30, c.etiqueta.length + 2)) })),
    celdas: (r: ConItems): (string | number)[] =>
      usados.map((c) => {
        const v = respuestasDe(r)[c.id];
        if (typeof v === 'boolean') return v ? 'Sí' : 'No';
        if (typeof v === 'number') return v;
        if (v !== null && v !== undefined) return String(v);
        return sinResponder(c, r) ? 'Sin responder' : '';
      }),
  };
}
