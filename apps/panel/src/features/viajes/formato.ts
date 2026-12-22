import type { ViajeFila } from './consulta';

/** Material del viaje: el de la lista o lo que escribió en "Otro". */
export function textoMaterial(v: Pick<ViajeFila, 'material' | 'material_otro'>): string {
  return v.material?.nombre ?? (v.material_otro ? `Otro: ${v.material_otro}` : '—');
}

/** De dónde salió: "Obra" es la misma obra de la volqueta (retiro de residuos, por ejemplo). */
export function textoOrigen(v: Pick<ViajeFila, 'cantera' | 'obra'>): string {
  const origen = v.cantera?.trim();
  if (!origen) return '—';
  return v.obra && /^(la )?(misma )?obra$/i.test(origen) ? `Obra ${v.obra.nombre}` : origen;
}

export const m3Texto = (v: number) => v.toLocaleString('es-CO', { maximumFractionDigits: 2 });

const hora = new Intl.DateTimeFormat('es-CO', { timeZone: 'America/Bogota', timeStyle: 'short' });

/** Solo la hora de Colombia (la fecha ya está en su columna). */
export function horaSola(iso: string | null): string {
  return iso ? hora.format(new Date(iso)) : '—';
}
