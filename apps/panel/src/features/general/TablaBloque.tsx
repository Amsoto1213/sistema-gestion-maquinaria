import { num, pesos } from '../rendimiento/rendimiento';
import type { Celda } from '../reportes/excel';
import type { Bloque, Columna } from './general';

const texto = (v: Celda, c: Columna) =>
  typeof v === 'number' ? (c.formato === 'pesos' ? pesos(v) : num(v, 3)) : (v ?? '');

/** Un bloque de la hoja, igual en pantalla y en el Excel. */
export function TablaBloque({ b }: { b: Bloque }) {
  // Las columnas para chulear a mano solo sirven en el papel.
  const visibles = b.columnas.map((c, i) => ({ c, i })).filter(({ c }) => !c.titulo.includes('✔') && c.titulo !== 'Dato correcto o nota');
  const fila = (f: Celda[], clave: string, clase: string) => (
    <tr key={clave} className={clase}>
      {visibles.map(({ c, i }) => (
        <td key={c.titulo} className={`py-1.5 pr-4 ${typeof f[i] === 'number' ? 'text-right tabular-nums' : ''}`}>{texto(f[i], c)}</td>
      ))}
    </tr>
  );
  return (
    <div>
      {b.titulo && <h3 className="text-sm font-semibold">{b.titulo}</h3>}
      {b.filas.length === 0 && b.vacio ? (
        <p className="mt-1 text-sm text-slate-500">{b.vacio}</p>
      ) : (
        <div className="mt-1 overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="border-b text-left text-xs text-slate-500">
              <tr>
                {visibles.map(({ c, i }) => (
                  <th key={c.titulo} className={`py-2 pr-4 font-medium ${b.filas.some((f) => typeof f[i] === 'number') ? 'text-right' : ''}`}>{c.titulo}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {b.filas.map((f, i) => fila(f, String(i), 'border-b'))}
              {(b.totales ?? []).map((f, i) => fila(f, `t${i}`, 'font-semibold'))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
