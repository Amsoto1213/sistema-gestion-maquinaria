import { sumarDias } from '../resumenes/resumenes';

const DIAS = ['DOM', 'LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB'];
const diaSemana = (f: string) => new Date(`${f}T00:00:00Z`).getUTCDay();

/** 'YYYY-MM-DD' → 'LUN'. */
export const diaCorto = (f: string) => DIAS[diaSemana(f)];

export const esDomingo = (f: string) => diaSemana(f) === 0;

/** Domingo de Pascua (algoritmo de Butcher). */
function pascua(a: number): string {
  const g = a % 19, c = Math.floor(a / 100), d = a % 100;
  const h = (19 * g + c - Math.floor(c / 4) - Math.floor((c - Math.floor((c + 8) / 25) + 1) / 3) + 15) % 30;
  const l = (32 + 2 * (c % 4) + 2 * Math.floor(d / 4) - h - (d % 4)) % 7;
  const m = Math.floor((g + 11 * h + 22 * l) / 451);
  const n = h + l - 7 * m + 114;
  return `${a}-${String(Math.floor(n / 31)).padStart(2, '0')}-${String((n % 31) + 1).padStart(2, '0')}`;
}

/** Los que la Ley Emiliani corre al lunes siguiente. */
const alLunes = (f: string) => sumarDias(f, (8 - diaSemana(f)) % 7);

/** Festivos de Colombia de un año: fecha → nombre. */
export function festivos(a: number): Map<string, string> {
  const p = pascua(a);
  return new Map([
    [`${a}-01-01`, 'Año Nuevo'],
    [alLunes(`${a}-01-06`), 'Reyes Magos'],
    [alLunes(`${a}-03-19`), 'San José'],
    [sumarDias(p, -3), 'Jueves Santo'],
    [sumarDias(p, -2), 'Viernes Santo'],
    [`${a}-05-01`, 'Día del Trabajo'],
    [sumarDias(p, 43), 'Ascensión'],
    [sumarDias(p, 64), 'Corpus Christi'],
    [sumarDias(p, 71), 'Sagrado Corazón'],
    [alLunes(`${a}-06-29`), 'San Pedro y San Pablo'],
    [`${a}-07-20`, 'Independencia'],
    [`${a}-08-07`, 'Batalla de Boyacá'],
    [alLunes(`${a}-08-15`), 'Asunción'],
    [alLunes(`${a}-10-12`), 'Día de la Raza'],
    [alLunes(`${a}-11-01`), 'Todos los Santos'],
    [alLunes(`${a}-11-11`), 'Independencia de Cartagena'],
    [`${a}-12-08`, 'Inmaculada Concepción'],
    [`${a}-12-25`, 'Navidad'],
  ]);
}

/** Por qué puede no haber registro ese día: 'Domingo', 'Festivo: …' o null si era laborable. */
export function descanso(f: string): string | null {
  const festivo = festivos(Number(f.slice(0, 4))).get(f);
  if (festivo) return `Festivo: ${festivo}`;
  return diaSemana(f) === 0 ? 'Domingo' : null;
}
