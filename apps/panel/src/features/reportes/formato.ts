// Cómo se muestran los datos de un reporte, igual en la tabla y en el Excel.

export const NOVEDADES: Record<string, string> = {
  varado: 'Varado',
  varado_combustible: 'Varado por combustible',
  pinchado: 'Pinchado',
  mantenimiento: 'Mantenimiento',
  lluvia: 'Lluvia',
  sin_acceso: 'Sin acceso',
  sin_frente: 'Sin frente de trabajo',
  otro: 'Otro',
};

/** Actividad de la lista o la escrita en "Otra". */
export function textoActividad(actividad: { nombre: string } | null, otra: string | null): string {
  if (actividad && otra) return `${actividad.nombre} (${otra})`;
  return actividad?.nombre ?? (otra ? `Otra: ${otra}` : '');
}

/**
 * Valor de las horas trabajadas con la tarifa de la lista de maquinaria.
 * Solo para equipos por horas; sin tarifa o sin horas, null.
 */
export function valorHoras(trabajado: number | null, unidad: string | undefined, tarifa: number | null | undefined): number | null {
  if (trabajado === null || unidad !== 'h' || tarifa === null || tarifa === undefined) return null;
  return Math.round(trabajado * tarifa);
}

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

/** HU-37: le falta la firma del representante de la obra. La de la administradora (historial) no cuenta. */
export function faltaFirmaObra(r: { representante_firmado_en: string | null; estado: string }): boolean {
  return r.representante_firmado_en === null && r.estado !== 'anulado';
}

const LETRA = { control: 'H', viaje: 'V', tanqueo: 'T' } as const;

/**
 * Número con que se cita un reporte (HU-38): el del recibo en papel si lo trae;
 * si no, el que le puso el servidor (H horas, V viaje, T tanqueo), que no cambia.
 */
export function textoRecibo(tipo: keyof typeof LETRA, r: { recibo: string | null; numero?: number | null }): string {
  return r.recibo || (r.numero ? `${LETRA[tipo]}-${String(r.numero).padStart(4, '0')}` : '—');
}

/** "Sí (2,5 h)", "Sí" o "No". */
export function textoStandby(r: { hubo_standby: boolean; horas_standby: number | null }): string {
  if (!r.hubo_standby) return 'No';
  return r.horas_standby === null ? 'Sí' : `Sí (${Number(r.horas_standby).toLocaleString('es-CO')} h)`;
}
