import { z } from 'zod';
import { supabase } from '../../lib/supabase';
import { hoyColombia } from '../rendimiento/rendimiento';
import { fechaCorta } from '../reportes/formato';
import { sumarDias } from '../resumenes/resumenes';

export type Periodo = { desde: string; hasta: string };

/** Día 31 = el último del mes, tenga los que tenga. */
export const ULTIMO_DIA = 31;

const corteSchema = z.discriminatedUnion('modo', [
  z.object({
    modo: z.literal('mes'),
    cierres: z.tuple([z.number().int().min(1).max(ULTIMO_DIA), z.number().int().min(1).max(ULTIMO_DIA)])
      .refine(([a, b]) => a !== b, 'Los dos cierres no pueden ser el mismo día.'),
  }),
  z.object({
    modo: z.literal('dias'),
    cada: z.number('Escriba cada cuántos días.').int('Escriba días completos.').min(1, 'Debe ser al menos un día.').max(93, 'Máximo 93 días.'),
    inicio: z.iso.date('Escriba la fecha en que empieza un corte.'),
  }),
]);
/** Dos cierres al mes, o cada tantos días desde una fecha. */
export type Corte = z.infer<typeof corteSchema>;

/** Mientras la administradora no lo cambie: del 1 al 15 y del 16 al último día. */
export const CORTE_INICIAL: Corte = { modo: 'mes', cierres: [15, ULTIMO_DIA] };

const CLAVE = 'corte_cobro';

export async function traerCorte(): Promise<Corte> {
  const { data, error } = await supabase.from('parametros').select('valor').eq('clave', CLAVE).maybeSingle();
  if (error) throw error;
  return corteSchema.safeParse(data?.valor).data ?? CORTE_INICIAL;
}

export const errorCorte = (c: Corte) => corteSchema.safeParse(c).error?.issues[0].message ?? null;

export async function guardarCorte(c: Corte) {
  const { error } = await supabase.from('parametros').upsert(
    { clave: CLAVE, valor: corteSchema.parse(c), descripcion: 'Corte del reporte general y de las cuentas de cobro' },
    { onConflict: 'clave' },
  );
  if (error) throw new Error('No se pudo guardar el corte.');
}

/** Cierres del mes que está a `salto` meses del de `fecha`, en orden. */
function cierresDelMes(fecha: string, salto: number, dias: readonly number[]) {
  const [anio, mes] = fecha.split('-').map(Number);
  const ultimo = new Date(Date.UTC(anio, mes + salto, 0)).toISOString().slice(0, 10);
  const enElMes = dias.map((d) => `${ultimo.slice(0, 8)}${String(Math.min(d, Number(ultimo.slice(8)))).padStart(2, '0')}`);
  return [...new Set(enElMes)].sort();
}

/** El corte completo en el que cae `fecha`. */
export function periodoDelCorte(fecha: string, c: Corte): Periodo {
  if (c.modo === 'dias') {
    const dias = (Date.parse(fecha) - Date.parse(c.inicio)) / 86_400_000;
    const desde = sumarDias(c.inicio, Math.floor(dias / c.cada) * c.cada);
    return { desde, hasta: sumarDias(desde, c.cada - 1) };
  }
  const cierres = [-1, 0, 1].flatMap((salto) => cierresDelMes(fecha, salto, c.cierres));
  const i = cierres.findIndex((x) => x >= fecha);
  return { desde: sumarDias(cierres[i - 1], 1), hasta: cierres[i] };
}

/** Los últimos cortes, del más nuevo al más viejo. El que está en curso va hasta hoy. */
export function ultimosPeriodos(cuantos: number, c: Corte, ahora = new Date()): Periodo[] {
  const hoy = hoyColombia(ahora);
  const lista = [{ desde: periodoDelCorte(hoy, c).desde, hasta: hoy }];
  while (lista.length < cuantos) lista.push(periodoDelCorte(sumarDias(lista[lista.length - 1].desde, -1), c));
  return lista;
}

export const clavePeriodo = (p: Periodo) => `${p.desde}_${p.hasta}`;
export const textoPeriodo = (p: Periodo) => `${fechaCorta(p.desde)} al ${fechaCorta(p.hasta)}`;
