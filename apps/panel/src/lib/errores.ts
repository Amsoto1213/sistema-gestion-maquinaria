/**
 * Lo que lee la persona cuando algo falla. Los mensajes del servidor en español
 * pasan igual; los técnicos (del navegador, Postgres o el código) se traducen a
 * qué pasó y qué hacer.
 */
export const GENERICO = 'Algo falló en el panel. Intente de nuevo; si sigue igual, avise a soporte.';

const TRADUCCIONES: [RegExp, string][] = [
  // Al publicar una versión, la página abierta busca archivos que ya no están.
  [/dynamically imported module|importing a module script|unable to preload/i, 'El panel se actualizó. Recargue la página para seguir.'],
  [/failed to fetch|networkerror|load failed|network request failed|err_internet/i, 'No hay conexión con el servidor. Revise el internet e intente de nuevo.'],
  [/jwt|refresh token|auth session missing/i, 'Su sesión se venció. Salga y vuelva a entrar.'],
  [/row-level security|permission denied/i, 'Su usuario no tiene permiso para hacer esto.'],
  [/statement timeout|timed? ?out|aborted/i, 'El servidor se demoró demasiado. Intente de nuevo o acorte las fechas.'],
  [/duplicate key/i, 'Eso ya existe. Revise los datos.'],
  [
    /violates .*constraint|invalid input|out of range|does not exist|schema cache|could not find|json object requested|null value in|syntax error|unexpected (token|end)|cannot read|is not a function|is not defined|is not iterable|of (undefined|null)|undefined is not|null is not|internal server error|bad gateway|service unavailable/i,
    GENERICO,
  ],
];

export function mensajeClaro(e: unknown): string {
  const m = typeof e === 'string' ? e : ((e as { message?: unknown } | null)?.message ?? '');
  if (typeof m !== 'string' || m.trim() === '') return GENERICO;
  return TRADUCCIONES.find(([patron]) => patron.test(m))?.[1] ?? m;
}

/** Cambia el mensaje del error antes de que lo muestre una pantalla; el original queda en la consola. */
export function aclararError(e: unknown) {
  if (!(e instanceof Error)) return;
  const claro = mensajeClaro(e);
  if (claro === e.message) return;
  console.error(e.message, e.stack);
  e.message = claro;
}
