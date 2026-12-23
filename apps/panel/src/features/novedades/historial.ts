// Registro de todas las novedades, abiertas y cerradas (HU-41). Nada se borra.
import { z } from 'zod';
import { supabase } from '../../lib/supabase';
import { TIPOS_CAMPO } from './novedades';

export const POR_PAGINA = 50;

export const RESULTADOS = {
  abierta: 'Abierta',
  corregida: 'Corregida',
  resuelta: 'Resuelta',
  descartada: 'Descartada',
} as const;
export type Resultado = keyof typeof RESULTADOS;

const fecha = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);

const filtrosSchema = z
  .object({
    equipo: z.uuid().optional().catch(undefined),
    origen: z.enum(['campo', 'preoperacional']).optional().catch(undefined),
    resultado: z.enum(Object.keys(RESULTADOS) as [Resultado]).optional().catch(undefined),
    desde: fecha.optional().catch(undefined),
    hasta: fecha.optional().catch(undefined),
    pagina: z.coerce.number().int().min(1).catch(1),
  })
  // Rango al revés: se intercambia en vez de devolver cero resultados.
  .transform((f) => (f.desde && f.hasta && f.desde > f.hasta ? { ...f, desde: f.hasta, hasta: f.desde } : f));

export type FiltrosHistorial = z.output<typeof filtrosSchema>;
export const CLAVES = ['equipo', 'origen', 'resultado', 'desde', 'hasta'] as const;
export type FormHistorial = Record<(typeof CLAVES)[number], string>;

export function filtrosDesdeUrl(params: URLSearchParams): FiltrosHistorial {
  return filtrosSchema.parse(Object.fromEntries([...CLAVES, 'pagina'].map((k) => [k, params.get(k) || undefined])));
}

export function filtrosAUrl(f: Partial<Record<(typeof CLAVES)[number], string | undefined>>, pagina = 1): URLSearchParams {
  const params = new URLSearchParams({ vista: 'historial' });
  for (const k of CLAVES) if (f[k]) params.set(k, f[k]);
  if (pagina > 1) params.set('pagina', String(pagina));
  return params;
}

/** El día siguiente, para incluir completo el "hasta". */
export function diaSiguiente(f: string): string {
  return new Date(Date.parse(`${f}T00:00:00Z`) + 86_400_000).toISOString().slice(0, 10);
}

const COLUMNAS = `
  id, origen, client_id, tipo, critico, descripcion, abierta_en, veces_reportada, estado, cierre, nota_cierre,
  bloqueada_en, orden_trabajo, mecanico_nombre, cerrada_en,
  equipo:equipos(codigo),
  obra:obras(nombre),
  reporta:perfiles!novedades_reportada_por_fkey(nombre),
  cierra:perfiles!novedades_cerrada_por_fkey(nombre),
  item:plantilla_items(numero, texto),
  apertura:preoperacionales!novedades_preoperacional_id_fkey(obra:obras(nombre), operador:perfiles!preoperacionales_operador_id_fkey(nombre))
`;

async function consultar(f: FiltrosHistorial) {
  let q = supabase.from('novedades').select(COLUMNAS, { count: 'exact' });
  if (f.equipo) q = q.eq('equipo_id', f.equipo);
  if (f.origen) q = q.eq('origen', f.origen);
  if (f.resultado === 'abierta') q = q.eq('estado', 'abierta');
  else if (f.resultado) q = q.eq('cierre', f.resultado);
  // Días de Colombia (UTC-5 todo el año).
  if (f.desde) q = q.gte('abierta_en', `${f.desde}T00:00:00-05:00`);
  if (f.hasta) q = q.lt('abierta_en', `${diaSiguiente(f.hasta)}T00:00:00-05:00`);
  const { data, error, count } = await q
    .order('abierta_en', { ascending: false })
    .order('id')
    .range((f.pagina - 1) * POR_PAGINA, f.pagina * POR_PAGINA - 1);
  if (error) throw error;
  return { filas: data, total: count ?? 0 };
}

export const traerHistorial = consultar;
export type NovedadRegistro = Awaited<ReturnType<typeof consultar>>['filas'][number];

type Titulo = Pick<NovedadRegistro, 'origen' | 'descripcion'> & { item: { numero: number; texto: string } | null };

export function tituloNovedad(n: Titulo): string {
  return n.item ? `${n.item.numero}. ${n.item.texto}` : (n.descripcion ?? '');
}

export function textoOrigen(n: Pick<NovedadRegistro, 'origen' | 'tipo'>): string {
  return n.origen === 'campo' ? (TIPOS_CAMPO[n.tipo ?? ''] ?? 'Campo') : 'Preoperacional';
}

export const resultadoDe = (n: Pick<NovedadRegistro, 'estado' | 'cierre'>): Resultado =>
  n.estado === 'abierta' ? 'abierta' : ((n.cierre as Resultado | null) ?? 'corregida');

/** Qué se decidió: la nota, o la orden de trabajo y el mecánico. */
export function textoDecision(n: Pick<NovedadRegistro, 'nota_cierre' | 'orden_trabajo' | 'mecanico_nombre'>): string {
  if (n.nota_cierre) return n.nota_cierre;
  return [n.orden_trabajo && `Orden de trabajo ${n.orden_trabajo}`, n.mecanico_nombre].filter(Boolean).join(' · ');
}
