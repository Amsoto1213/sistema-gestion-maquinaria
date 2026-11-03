// Cómo se muestran los datos de un reporte, igual en la tabla y en el Excel.

export const NOVEDADES: Record<string, string> = {
  varado: 'Varado',
  varado_combustible: 'Varado por combustible',
  pinchado: 'Pinchado',
  mantenimiento: 'Mantenimiento',
  otro: 'Otro',
};

export const ESTADOS: Record<string, string> = {
  enviado: 'Enviado',
  a_revisar: 'A revisar',
  anulado: 'Anulado',
};

export function textoNovedades(novedades: string[], otro: string | null): string {
  return novedades
    .map((n) => (n === 'otro' && otro ? `Otro: ${otro}` : (NOVEDADES[n] ?? n)))
    .join(', ');
}

const fechaHoraColombia = new Intl.DateTimeFormat('es-CO', {
  timeZone: 'America/Bogota',
  dateStyle: 'short',
  timeStyle: 'short',
});

/** timestamptz → hora de Colombia, que es la que entiende la obra. */
export function horaColombia(iso: string | null): string {
  return iso ? fechaHoraColombia.format(new Date(iso)) : '';
}

/** 'YYYY-MM-DD' → 'DD/MM/YYYY' sin pasar por Date (evita correrse un día por zona horaria). */
export function fechaCorta(fecha: string): string {
  const [a, m, d] = fecha.split('-');
  return `${d}/${m}/${a}`;
}
