import { z } from 'zod';

/**
 * Tipos de reporte que el panel sabe consultar. Hoy solo el control diario;
 * el preoperacional (S3), tanqueos y viajes (S4) se suman con una entrada.
 */
export const TIPOS_REPORTE = {
  control_diario: { etiqueta: 'Control diario', tabla: 'reportes_diarios' },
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
    pagina: z.coerce.number().int().min(1).catch(1),
  })
  .transform((f) =>
    // Rango al revés: se intercambia en vez de devolver cero resultados.
    f.desde && f.hasta && f.desde > f.hasta ? { ...f, desde: f.hasta, hasta: f.desde } : f,
  );

export type Filtros = z.output<typeof filtrosSchema>;

const CLAVES = ['tipo', 'obra', 'equipo', 'persona', 'desde', 'hasta', 'pagina'] as const;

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
  for (const clave of ['obra', 'equipo', 'persona', 'desde', 'hasta'] as const) {
    const valor = f[clave];
    if (valor) params.set(clave, valor);
  }
  if (f.pagina && f.pagina > 1) params.set('pagina', String(f.pagina));
  return params;
}
