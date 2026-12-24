import { useState } from 'react';
import { useLocation, useRouteError } from 'react-router';
import { GENERICO, mensajeClaro } from '../../lib/errores';
import { horaColombia } from '../reportes/formato';

const boton = 'rounded-md px-4 py-2 text-sm';

/** Lo que se ve si una pantalla falla: qué hacer y, aparte, el detalle para soporte. */
export function PantallaError() {
  const error = useRouteError();
  const { pathname, search } = useLocation();
  const [cuando] = useState(() => new Date().toISOString());
  const [copiado, setCopiado] = useState(false);
  // Una falla del código siempre viene en inglés: si no tiene traducción, el mensaje general.
  const claro = mensajeClaro(error);
  const mensaje = error instanceof Error && claro === error.message ? GENERICO : claro;
  const detalle = [
    `${horaColombia(cuando)} · ${pathname}${search}`,
    error instanceof Error ? (error.stack ?? error.message) : JSON.stringify(error),
  ].join('\n');
  return (
    <main className="mx-auto max-w-xl p-6">
      <section role="alert" className="mt-6 rounded-lg bg-white p-6 shadow-sm">
        <h2 className="text-lg font-semibold">Esta pantalla no se pudo mostrar</h2>
        <p className="mt-2 text-slate-600">{mensaje}</p>
        <p className="mt-2 text-sm text-slate-500">Lo que ya estaba guardado sigue guardado. Lo que estaba escribiendo toca escribirlo otra vez.</p>
        <div className="mt-5 flex gap-2">
          <button type="button" className={`${boton} bg-indigo-600 text-white hover:bg-indigo-500`} onClick={() => window.location.reload()}>
            Recargar la página
          </button>
          {/* Con recarga: así arranca limpio aunque la falla venga de datos en memoria. */}
          <a href="/" className={`${boton} border border-slate-300 text-slate-700 hover:border-indigo-500 hover:bg-indigo-50`}>
            Ir a Hoy
          </a>
        </div>
        <details className="mt-5 text-sm text-slate-500">
          <summary className="cursor-pointer hover:text-slate-700">Detalle para soporte</summary>
          <button
            type="button"
            className="mt-2 text-indigo-700 hover:underline"
            onClick={() => void navigator.clipboard.writeText(detalle).then(() => setCopiado(true), () => setCopiado(false))}
          >
            {copiado ? 'Copiado' : 'Copiar'}
          </button>
          <pre className="mt-1 max-h-48 overflow-auto rounded-md bg-slate-50 p-3 text-xs whitespace-pre-wrap">{detalle}</pre>
        </details>
      </section>
    </main>
  );
}
