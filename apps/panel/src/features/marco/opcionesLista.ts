// Cuentas de la lista desplegable (Lista.tsx): dónde se abre y a cuál saltar.
export type OpcionLista = { valor: string; texto: string; apagada: boolean };
export type Sitio = { left: number; minWidth: number; maxHeight: number; top?: number; bottom?: number };

const ALTO_MAXIMO = 320;
const AIRE = 4;

/** Debajo del campo, o encima si abajo no cabe. Nunca lo tapa. */
export function sitioDeLista(
  campo: { left: number; top: number; bottom: number; width: number },
  altoVentana: number,
  opciones: number,
): Sitio {
  const necesita = Math.min(ALTO_MAXIMO, opciones * 36 + 10);
  const abajo = altoVentana - campo.bottom - AIRE * 2;
  const arriba = campo.top - AIRE * 2;
  const base = { left: campo.left, minWidth: campo.width };
  return abajo >= necesita || abajo >= arriba
    ? { ...base, top: campo.bottom + AIRE, maxHeight: Math.min(ALTO_MAXIMO, abajo) }
    : { ...base, bottom: altoVentana - campo.top + AIRE, maxHeight: Math.min(ALTO_MAXIMO, arriba) };
}

/** La siguiente opción que se puede escoger, o la misma si no hay más. */
export function mover(opciones: OpcionLista[], desde: number, paso: 1 | -1): number {
  for (let i = desde + paso; i >= 0 && i < opciones.length; i += paso) if (!opciones[i].apagada) return i;
  return desde;
}

/** Escribir letras salta a la primera que empieza así, sin importar mayúsculas ni tildes. */
export function buscar(opciones: OpcionLista[], escrito: string): number {
  const plano = (t: string) => t.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
  return opciones.findIndex((o) => !o.apagada && plano(o.texto).startsWith(plano(escrito)));
}
