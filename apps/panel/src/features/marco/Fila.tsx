import type { MouseEvent, ReactNode } from 'react';
import { clicAbre } from './clic';

/**
 * Fila de tabla que se ilumina al pasar el mouse y abre su detalle con un clic
 * en cualquier parte (guía de UI §6). Sin `alAbrir` es una fila normal: solo se
 * ilumina lo que abre algo. Con un formulario abierto tampoco lleva `alAbrir`:
 * un clic de más en la fila no debe borrar lo que se está escribiendo. El teclado usa el botón o enlace que lleva la fila.
 */
export function FilaClic({
  alAbrir,
  abierta = false,
  className = '',
  children,
}: {
  alAbrir?: (() => void) | undefined;
  abierta?: boolean;
  className?: string;
  children: ReactNode;
}) {
  if (!alAbrir) return <tr className={`${abierta ? 'fila-abierta' : ''} ${className}`}>{children}</tr>;
  const alClic = (e: MouseEvent<HTMLTableRowElement>) => {
    if (clicAbre(e.target as Element, window.getSelection()?.toString() ?? '', e.detail)) alAbrir();
  };
  return (
    <tr onClick={alClic} className={`fila-clic ${abierta ? 'fila-abierta' : ''} ${className}`}>
      {children}
    </tr>
  );
}

/** El + / − al comienzo de la fila: dice que hay detalle y sirve con teclado. */
export function BotonDetalle({ abierto, alternar }: { abierto: boolean; alternar: () => void }) {
  return (
    <button
      type="button"
      onClick={alternar}
      aria-expanded={abierto}
      aria-label={abierto ? 'Cerrar detalle' : 'Ver detalle'}
      className="w-6 rounded font-semibold text-indigo-700 hover:bg-indigo-200"
    >
      {abierto ? '−' : '+'}
    </button>
  );
}
