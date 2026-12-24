import { z } from 'zod';

/**
 * Tipos de reporte que el panel sabe consultar. Uno nuevo se suma con una
 * entrada aquí y su consulta y tabla en la página.
 */
export const TIPOS_REPORTE = {
  control_diario: { etiqueta: 'Control diario', tabla: 'reportes_diarios' },
  preoperacional: { etiqueta: 'Preoperacional', tabla: 'preoperacionales' },
  viajes: { etiqueta: 'Viajes de volqueta', tabla: 'viajes_material' },
  tanqueos: { etiqueta: 'Tanqueos', tabla: 'tanqueos' },
} as const;

export type TipoReporte = keyof typeof TIPOS_REPORTE;

const fecha = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);

/**
 * Filtros de HU-21: tipo, obra, equipo, persona y fechas. Viajan en la URL,
 * así que un valor raro (enlace editado a mano) se descarta en vez de romper.
 */
export const filtrosSchema = z
  .object({
    tipo: z.enum(Object.keys(TIPOS_REPORTE) as [TipoReporte]).catch('control_diario'),
    obra: z.uuid().optional().catch(undefined),
    equipo: z.uuid().optional().catch(undefined),
    persona: z.uuid().optional().catch(undefined),
    desde: fecha.optional().catch(undefined),
    hasta: fecha.optional().catch(undefined),
    // Preoperacional: solo los Restringidos que esperan Vo.Bo., o solo los que ya lo tienen.
    vobo: z.enum(['pendiente', 'dado']).optional().catch(undefined),
    // Tanqueos (HU-32): quién lo pagó.
    pago: z.enum(['hyn', 'por_cobrar', 'sin_marcar']).optional().catch(undefined),
    pagina: z.coerce.number().int().min(1).catch(1),
  })
  .transform((f) =>
    // Rango al revés: se intercambia en vez de devolver cero resultados.
    f.desde && f.hasta && f.desde > f.hasta ? { ...f, desde: f.hasta, hasta: f.desde } : f,
  );

export type Filtros = z.output<typeof filtrosSchema>;

const CLAVES = ['tipo', 'obra', 'equipo', 'persona', 'desde', 'hasta', 'vobo', 'pago', 'pagina'] as const;

export function filtrosDesdeUrl(params: URLSearchParams): Filtros {
  const crudo: Record<string, string | undefined> = {};
  for (const clave of CLAVES) {
    const valor = params.get(clave);
    crudo[clave] = valor === null || valor === '' ? undefined : valor;
  }
  return filtrosSchema.parse(crudo);
}

/** Solo lo que no es el valor por defecto, para que la URL quede corta. */
export function filtrosAUrl(f: Partial<Filtros>): URLSearchParams {
  const params = new URLSearchParams();
  if (f.tipo && f.tipo !== 'control_diario') params.set('tipo', f.tipo);
  for (const clave of ['obra', 'equipo', 'persona', 'desde', 'hasta', 'vobo', 'pago'] as const) {
    const valor = f[clave];
    if (valor) params.set(clave, valor);
  }
  if (f.pagina && f.pagina > 1) params.set('pagina', String(f.pagina));
  return params;
}

type Formulario = Partial<Record<Exclude<keyof Filtros, 'pagina'>, string>>;

/**
 * URL para lo que hay en el formulario de filtros: valores normalizados igual
 * que los de la URL, página 1, sin Vo.Bo. fuera del preoperacional y sin quién
 * pagó fuera de los tanqueos.
 */
export function urlDelFormulario(form: Formulario): URLSearchParams {
  const crudo = Object.fromEntries(Object.entries(form).map(([k, v]) => [k, v === '' ? undefined : v]));
  const f = filtrosSchema.parse({ ...crudo, pagina: 1 });
  return filtrosAUrl({
    ...f,
    vobo: f.tipo === 'preoperacional' ? f.vobo : undefined,
    pago: f.tipo === 'tanqueos' ? f.pago : undefined,
  });
}

/** ¿El formulario pide algo distinto de lo que ya muestra la URL? (sin contar la página) */
export function cambiaronFiltros(form: Formulario, actuales: Filtros): boolean {
  return urlDelFormulario(form).toString() !== filtrosAUrl({ ...actuales, pagina: 1 }).toString();
}

/** Si una consulta de Reportes (`['reportes', filtros]`) trae las mismas columnas que piden estos filtros. */
export function mismoTipo(clave: readonly unknown[] | undefined, f: Pick<Filtros, 'tipo'>): boolean {
  return (clave?.[1] as Partial<Filtros> | undefined)?.tipo === f.tipo;
}
