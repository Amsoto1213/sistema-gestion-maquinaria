import { z } from 'zod';
import { supabase } from '../../lib/supabase';
import { esVehiculo } from '../equipos/equipos';
import { traerCampos } from '../formularios/formularios';
import { filtrosRendimiento, type FiltrosRendimiento } from '../rendimiento/rendimiento';
import { traerTodo } from '../reportes/consulta';
import { filtrosSchema } from '../reportes/filtros';
import { traerTodoTanqueos } from '../tanqueos/consulta';
import { traerTodoViajes } from '../viajes/consulta';
import { diasEntre, type DatosGeneral } from './general';

export type FiltrosGeneral = FiltrosRendimiento & { equipo: string };

export function filtrosGeneral(params: URLSearchParams, ahora = new Date()): FiltrosGeneral {
  return { ...filtrosRendimiento(params, ahora), equipo: z.uuid().safeParse(params.get('equipo')).data ?? '' };
}

/** Días que caben en un reporte: más es otra cosa (y muchas filas). */
export const MAX_DIAS = 93;

export function errorFiltros(f: FiltrosGeneral): string | null {
  if (!f.obra && !f.equipo) return 'Elija una obra o una máquina.';
  if (diasEntre(f.desde, f.hasta).length > MAX_DIAS) return 'El periodo es muy largo: máximo tres meses.';
  return null;
}

async function traerMaquina(id: string) {
  const { data, error } = await supabase.from('equipos').select('codigo, tipo, tipo_eq:tipos_equipo(familia)').eq('id', id).single();
  if (error) throw error;
  return { codigo: data.codigo, tipo: data.tipo, vehiculo: esVehiculo(data.tipo_eq?.familia ?? null) };
}

/** Días en que estas máquinas reportaron en otra obra: no son días sin registro. */
async function traerEnOtraObra(f: FiltrosGeneral, codigos: string[]) {
  const dias = new Map<string, string>();
  const LOTE = 1000;
  for (let i = 0; codigos.length > 0; i += LOTE) {
    const { data, error } = await supabase
      .from('reportes_diarios')
      .select('id, fecha, obra:obras(nombre), equipo:equipos!inner(codigo)')
      .in('equipo.codigo', codigos)
      .neq('estado', 'anulado')
      .or(`obra_id.is.null,obra_id.neq.${f.obra}`)
      .gte('fecha', f.desde)
      .lte('fecha', f.hasta)
      .order('id')
      .range(i, i + LOTE - 1);
    if (error) throw error;
    for (const r of data) dias.set(`${r.equipo.codigo}|${r.fecha}`, r.obra?.nombre ?? 'sin obra fija');
    if (data.length < LOTE) break;
  }
  return dias;
}

/** Días enteros con la máquina parada: tampoco falta su control. */
async function traerParadas(f: FiltrosGeneral, codigos: string[]): Promise<ReadonlySet<string>> {
  if (codigos.length === 0) return new Set();
  const { data, error } = await supabase.rpc('dias_parados', { p_equipos: codigos, p_desde: f.desde, p_hasta: f.hasta });
  if (error) throw error;
  return new Set((data as { equipo: string; fecha: string }[]).map((x) => `${x.equipo}|${x.fecha}`));
}

export async function traerGeneral(f: FiltrosGeneral): Promise<DatosGeneral> {
  const filtros = filtrosSchema.parse({
    obra: f.obra || undefined, equipo: f.equipo || undefined, desde: f.desde, hasta: f.hasta, pagina: 1,
  });
  const [controles, tanqueos, viajes, campos, maquina] = await Promise.all([
    traerTodo(filtros),
    traerTodoTanqueos(filtros),
    traerTodoViajes(filtros),
    traerCampos(),
    f.equipo ? traerMaquina(f.equipo) : null,
  ]);
  const codigos = [...new Set([...controles.map((r) => r.equipo?.codigo), maquina?.codigo].filter((c) => c !== undefined))];
  const [enOtraObra, paradas] = await Promise.all([f.obra ? traerEnOtraObra(f, codigos) : undefined, traerParadas(f, codigos)]);
  return { desde: f.desde, hasta: f.hasta, controles, tanqueos, viajes, campos, maquina, enOtraObra, paradas };
}
