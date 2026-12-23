import { useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router';
import { FilaClic } from '../marco/Fila';
import { pesos } from '../rendimiento/rendimiento';
import { alcanceDe, periodoDe, traerCuentas } from './cobros';

/** HU-36: las cuentas de cobro hechas, de la más nueva a la más vieja. */
export function CuentasPage() {
  const ir = useNavigate();
  const cuentas = useQuery({ queryKey: ['cuentas'], queryFn: traerCuentas });
  return (
    <main className="space-y-4 p-6">
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex items-start gap-4">
          <div className="flex-1">
            <h2 className="text-base font-semibold">Cuentas de cobro</h2>
            <p className="mt-1 text-sm text-slate-500">
              Se hacen desde el reporte general: elija la obra o la máquina y las fechas, y toque Hacer cuenta de cobro.
            </p>
          </div>
          <Link to="/general" className="shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white">
            Ir al reporte general
          </Link>
        </div>
        {cuentas.isPending ? (
          <p className="mt-4 text-sm text-slate-500">Cargando…</p>
        ) : cuentas.isError ? (
          <p className="mt-4 text-sm text-red-600">{cuentas.error.message}</p>
        ) : cuentas.data.length === 0 ? (
          <p className="mt-4 text-sm text-slate-500">Todavía no hay cuentas de cobro.</p>
        ) : (
          <div className="mt-4 overflow-x-auto">
            <table className="w-full text-sm">
              <thead className="border-b text-left text-xs text-slate-500">
                <tr>
                  <th className="py-2 pr-4 pl-3 font-medium">N.º</th>
                  <th className="py-2 pr-4 font-medium">Cobrar a</th>
                  <th className="py-2 pr-4 font-medium">Obra o máquina</th>
                  <th className="py-2 pr-4 font-medium">Periodo</th>
                  <th className="py-2 pr-4 text-right font-medium">Total</th>
                  <th className="py-2 pr-4 font-medium">Estado</th>
                </tr>
              </thead>
              <tbody>
                {cuentas.data.map((c) => (
                  <FilaClic key={c.id} alAbrir={() => void ir(`/cuentas/${c.id}`)} className="border-b last:border-0">
                    <td className="py-2 pr-4 pl-3">
                      <Link to={`/cuentas/${c.id}`} className="font-medium text-indigo-700 hover:underline">
                        {c.numero}
                      </Link>
                    </td>
                    <td className="py-2 pr-4">{c.cobrar_a}</td>
                    <td className="py-2 pr-4">{alcanceDe(c)}</td>
                    <td className="py-2 pr-4">{periodoDe(c)}</td>
                    <td className="py-2 pr-4 text-right tabular-nums">{pesos(Number(c.total))}</td>
                    <td className={`py-2 pr-4 ${c.anulada_en ? 'text-red-600' : ''}`}>{c.anulada_en ? 'Anulada' : 'Vigente'}</td>
                  </FilaClic>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </main>
  );
}
