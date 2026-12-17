import { supabase } from '../../lib/supabase';

export async function traerObras() {
  const { data, error } = await supabase
    .from('obras')
    .select('id, nombre, direccion, responsable, contratista, inicio, cierre, activa')
    .order('activa', { ascending: false })
    .order('nombre');
  if (error) throw error;
  return data;
}

export type ObraFila = Awaited<ReturnType<typeof traerObras>>[number];

export type DatosObra = { nombre: string; direccion: string; contratista: string; responsable: string; inicio: string };

export function datosDe(o: ObraFila): DatosObra {
  return {
    nombre: o.nombre,
    direccion: o.direccion ?? '',
    contratista: o.contratista ?? '',
    responsable: o.responsable ?? '',
    inicio: o.inicio ?? '',
  };
}

/** Revisa lo que escribió la administradora; null si está bien. */
export function errorObra(d: DatosObra): string | null {
  if (!d.nombre.trim()) return 'Escriba el nombre de la obra.';
  if (d.nombre.trim().length > 120) return 'El nombre es muy largo (máximo 120 letras).';
  for (const [campo, texto] of [['contratista', d.contratista], ['responsable', d.responsable], ['dirección', d.direccion]] as const) {
    if (texto.trim().length > 120) return `El ${campo} es muy largo (máximo 120 letras).`;
  }
  if (d.inicio && !/^\d{4}-\d{2}-\d{2}$/.test(d.inicio)) return 'Revise la fecha de inicio.';
  return null;
}

/** HU-04: crea (sin id) o edita una obra. activa=false la cierra (el servidor exige que esté vacía). */
export async function guardarObra(d: DatosObra & { id?: string; activa?: boolean }) {
  const error = errorObra(d);
  if (error) throw new Error(error);
  const { data, error: e } = await supabase.rpc('guardar_obra', {
    p: { ...d, inicio: d.inicio || null },
  });
  if (e) throw new Error(e.message || 'No se pudo guardar la obra.');
  return data;
}

export async function traerTarifas() {
  const { data, error } = await supabase
    .from('equipos')
    .select('id, codigo, tipo, unidad, tarifa:tarifas_equipo(tarifa_hora)')
    .eq('activo', true)
    .order('codigo');
  if (error) throw error;
  return data;
}

export type TarifaFila = Awaited<ReturnType<typeof traerTarifas>>[number];

/** '125.000' o '125000' → 125000. Null si no es un valor en pesos válido. */
export function leerPesos(texto: string): number | null {
  const limpio = texto.trim().replace(/[$\s.]/g, '');
  if (!/^\d{1,12}$/.test(limpio)) return null;
  return Number(limpio);
}

/** Vacío borra la tarifa del equipo. */
export async function guardarTarifa(equipoId: string, texto: string) {
  if (texto.trim() === '') {
    const { error } = await supabase.from('tarifas_equipo').delete().eq('equipo_id', equipoId);
    if (error) throw error;
    return;
  }
  const valor = leerPesos(texto);
  if (valor === null) throw new Error('Escriba la tarifa en pesos, sin decimales.');
  const { error } = await supabase
    .from('tarifas_equipo')
    .upsert({ equipo_id: equipoId, tarifa_hora: valor }, { onConflict: 'equipo_id' });
  if (error) throw error;
}
