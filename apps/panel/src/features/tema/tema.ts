/** Tema del panel: claro, oscuro o el que tenga el computador (por defecto). */
export type PreferenciaTema = 'sistema' | 'claro' | 'oscuro';

/** Clave en localStorage. index.html la lee antes de pintar para no parpadear. */
export const CLAVE_TEMA = 'hyn-tema';

export const OPCIONES_TEMA: { valor: PreferenciaTema; etiqueta: string }[] = [
  { valor: 'sistema', etiqueta: 'Tema: automático' },
  { valor: 'claro', etiqueta: 'Tema: claro' },
  { valor: 'oscuro', etiqueta: 'Tema: oscuro' },
];

export function leerPreferencia(valor: string | null | undefined): PreferenciaTema {
  return valor === 'claro' || valor === 'oscuro' ? valor : 'sistema';
}

export function esOscuro(pref: PreferenciaTema, sistemaOscuro: boolean): boolean {
  return pref === 'oscuro' || (pref === 'sistema' && sistemaOscuro);
}

const consultaOscuro = () => window.matchMedia('(prefers-color-scheme: dark)');

export function preferenciaGuardada(): PreferenciaTema {
  try {
    return leerPreferencia(localStorage.getItem(CLAVE_TEMA));
  } catch {
    return 'sistema';
  }
}

/** Pone o quita la clase `dark` en <html> (ver tema-oscuro.css). */
export function aplicarTema(pref: PreferenciaTema): void {
  const oscuro = esOscuro(pref, consultaOscuro().matches);
  document.documentElement.classList.toggle('dark', oscuro);
  document.documentElement.style.colorScheme = oscuro ? 'dark' : 'light';
}

export function guardarPreferencia(pref: PreferenciaTema): void {
  try {
    if (pref === 'sistema') localStorage.removeItem(CLAVE_TEMA);
    else localStorage.setItem(CLAVE_TEMA, pref);
  } catch {
    // Sin localStorage (modo privado estricto): el tema dura lo que la pestaña.
  }
  aplicarTema(pref);
}

/** Si la preferencia es "automático", sigue los cambios del computador. */
export function seguirSistema(pref: PreferenciaTema): () => void {
  if (pref !== 'sistema') return () => {};
  const consulta = consultaOscuro();
  const alCambiar = () => aplicarTema('sistema');
  consulta.addEventListener('change', alCambiar);
  return () => consulta.removeEventListener('change', alCambiar);
}
