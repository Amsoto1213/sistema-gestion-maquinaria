import { supabase } from '../../lib/supabase';

export async function traerObras() {
  const { data, error } = await supabase
    .from('obras')
    .select('id, nombre, responsable, contratista, activa')
    .order('activa', { ascending: false })
    .order('nombre');
  if (error) throw error;
  return data;
}

export type ObraFila = Awaited<ReturnType<typeof traerObras>>[number];

/** Ingeniero o residente de la obra (MTO-PRC-003). Vacío lo borra. */
export async function guardarResponsable(obraId: string, responsable: string) {
  const texto = responsable.trim();
  if (texto.length > 120) throw new Error('El nombre es muy largo (máximo 120 letras).');
  const { error } = await supabase.from('obras').update({ responsable: texto || null }).eq('id', obraId);
  if (error) throw error;
}

/** Contratista o cliente de la obra (UT SLG 23, Construarquing…). Vacío lo borra. */
export async function guardarContratista(obraId: string, contratista: string) {
  const texto = contratista.trim();
  if (texto.length > 120) throw new Error('El nombre es muy largo (máximo 120 letras).');
  const { error } = await supabase.from('obras').update({ contratista: texto || null }).eq('id', obraId);
  if (error) throw error;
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
