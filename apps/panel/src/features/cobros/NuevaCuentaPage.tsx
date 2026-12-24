import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router';
import { errorFiltros, filtrosGeneral, type FiltrosGeneral } from '../general/consulta';
import { num, pesos } from '../rendimiento/rendimiento';
import { traerCatalogos } from '../reportes/consulta';
import { fechaCorta } from '../reportes/formato';
import {
  armarCuenta,
  claveDe,
  crearCuenta,
  descripcionDe,
  leerCantidad,
  leerPesos,
  subtotal,
  sugerirCliente,
  totalBorrador,
  traerCuentas,
  traerPendiente,
  valorTexto,
  type Borrador,
  type Otro,
  type PorCobrar,
} from './cobros';

const entrada = 'rounded-md border border-slate-300 px-2 py-1 text-sm disabled:opacity-40';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50';
const boton = 'w-36 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';
const td = 'py-2 pr-4 align-top';

function Formulario({ f, p, cliente }: { f: FiltrosGeneral; p: PorCobrar; cliente: { cobrar_a: string; nit: string } }) {
  const consultas = useQueryClient();
  const navegar = useNavigate();
  // Un solo identificador por cuenta: si la red falla y toca de nuevo, no se duplica.
  const [id] = useState(() => crypto.randomUUID());
  const [error, setError] = useState<string | null>(null);
  const [b, setB] = useState<Borrador>({
    ...cliente, notas: '', numero: String(p.siguiente), valores: {}, fuera: [], otros: [],
  });
  const poner = (c: Partial<Borrador>) => (setError(null), setB((a) => ({ ...a, ...c })));
  const ponerOtro = (clave: string, c: Partial<Otro>) =>
    poner({ otros: b.otros.map((o) => (o.clave === clave ? { ...o, ...c } : o)) });
  const crear = useMutation({
    mutationFn: crearCuenta,
    onSuccess: (nueva) => {
      // En qué cuentas va cada reporte ya cambió.
      consultas.removeQueries({ queryKey: ['por-cobrar'] });
      void consultas.invalidateQueries({ queryKey: ['cuentas'] });
      void navegar(`/cuentas/${nueva}`, { replace: true });
    },
    onError: (e) => setError(e.message),
  });
  const guardar = () => {
    const r = armarCuenta(id, f, p, b);
    if (r.ok) crear.mutate(r.cuenta);
    else setError(r.error);
  };
  const dudosos = p.renglones.reduce((s, r) => s + (b.fuera.includes(claveDe(r)) ? 0 : r.a_revisar), 0);

  return (
    <>
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="grid gap-3 sm:grid-cols-4">
          <label className="text-sm sm:col-span-2">
            Cobrar a
            <input className={`${entrada} block w-full`} maxLength={120} value={b.cobrar_a} onChange={(e) => poner({ cobrar_a: e.target.value })} />
          </label>
          <label className="text-sm">
            NIT o cédula
            <input className={`${entrada} block w-full`} maxLength={30} value={b.nit} onChange={(e) => poner({ nit: e.target.value })} />
          </label>
          <label className="text-sm">
            Número de la cuenta
            <input className={`${entrada} block w-full`} disabled={!p.primera} value={b.numero} onChange={(e) => poner({ numero: e.target.value })} />
          </label>
        </div>
        {p.primera && (
          <p className="mt-2 text-xs text-slate-500">
            Es la primera cuenta del sistema: escriba el número que sigue en sus cuentas. De ahí en adelante sigue solo.
          </p>
        )}
      </section>

      <section className="rounded-lg bg-white p-5 shadow-sm">
        {p.en_otras_cuentas.length > 0 && (
          <p className="mb-3 text-sm text-slate-500">
            De estas fechas,{' '}
            {p.en_otras_cuentas.map((c, i) => (
              <Fragment key={c.id}>
                {i > 0 && (i === p.en_otras_cuentas.length - 1 ? ' y ' : ', ')}
                {c.reportes === 1 ? '1 reporte ya va' : `${c.reportes} reportes ya van`} en la{' '}
                <Link to={`/cuentas/${c.id}`} className="text-indigo-700 hover:underline">cuenta N.º {c.numero}</Link>
              </Fragment>
            ))}
            . Se pueden cobrar también en esta.
          </p>
        )}
        {p.sin_horas > 0 && (
          <p className="mb-3 rounded-md bg-amber-50 px-3 py-2 text-sm text-amber-800">
            Controles diarios sin horas o con horas en contra, que no se cobran: {p.sin_horas}. Corríjalos en Reportes para incluirlos.
          </p>
        )}
        {dudosos > 0 && (
          <p className="mb-3 rounded-md bg-amber-50 px-3 py-2 text-sm text-amber-800">
            Reportes a revisar que van en esta cuenta: {dudosos}.
          </p>
        )}
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="border-b text-left text-xs text-slate-500">
              <tr>
                <th className="w-16 py-2 pr-4 font-medium">Cobrar</th>
                <th className="py-2 pr-4 font-medium">Concepto</th>
                <th className="w-32 py-2 pr-4 text-right font-medium">Cantidad</th>
                <th className="w-40 py-2 pr-4 font-medium">Valor unitario</th>
                <th className="w-36 py-2 pr-4 text-right font-medium">Valor</th>
              </tr>
            </thead>
            <tbody>
              {p.renglones.map((r) => {
                const clave = claveDe(r);
                const fuera = b.fuera.includes(clave);
                const texto = descripcionDe(r);
                const v = subtotal(r.cantidad, leerPesos(valorTexto(r, b)));
                return (
                  <tr key={clave} className="border-b">
                    <td className={td}>
                      <input
                        type="checkbox"
                        aria-label={`Cobrar ${texto}`}
                        checked={!fuera}
                        onChange={() => poner({ fuera: fuera ? b.fuera.filter((x) => x !== clave) : [...b.fuera, clave] })}
                      />
                    </td>
                    <td className={td}>
                      {texto}
                      <span className="block text-xs text-slate-500">
                        {[
                          `${r.reportes} ${r.reportes === 1 ? 'reporte' : 'reportes'}`,
                          r.standby > 0 && `${r.standby} con standby`,
                          r.a_revisar > 0 && `${r.a_revisar} a revisar`,
                        ].filter(Boolean).join(' · ')}
                      </span>
                    </td>
                    <td className={`${td} text-right tabular-nums`}>
                      {num(r.cantidad, 1)} {r.tipo === 'horas' ? 'h' : r.cantidad === 1 ? 'viaje' : 'viajes'}
                    </td>
                    <td className={td}>
                      <input
                        className={`${entrada} w-32 text-right`}
                        inputMode="numeric"
                        aria-label={`Valor unitario de ${texto}`}
                        disabled={fuera}
                        value={valorTexto(r, b)}
                        onChange={(e) => poner({ valores: { ...b.valores, [clave]: e.target.value } })}
                      />
                    </td>
                    <td className={`${td} text-right tabular-nums`}>{fuera ? '—' : pesos(v)}</td>
                  </tr>
                );
              })}
              {b.otros.map((o) => (
                <tr key={o.clave} className="border-b">
                  <td className={td}>
                    <button type="button" className="text-xs text-red-600 hover:underline" onClick={() => poner({ otros: b.otros.filter((x) => x !== o) })}>
                      Quitar
                    </button>
                  </td>
                  <td className={td}>
                    <input className={`${entrada} w-full`} aria-label="Descripción" placeholder="Por ejemplo: días de standby, transporte" value={o.descripcion} onChange={(e) => ponerOtro(o.clave, { descripcion: e.target.value })} />
                  </td>
                  <td className={`${td} text-right`}>
                    <input className={`${entrada} w-20 text-right`} inputMode="decimal" aria-label="Cantidad" value={o.cantidad} onChange={(e) => ponerOtro(o.clave, { cantidad: e.target.value })} />
                  </td>
                  <td className={td}>
                    <input className={`${entrada} w-32 text-right`} inputMode="numeric" aria-label="Valor unitario" value={o.valor} onChange={(e) => ponerOtro(o.clave, { valor: e.target.value })} />
                  </td>
                  <td className={`${td} text-right tabular-nums`}>{pesos(subtotal(leerCantidad(o.cantidad), leerPesos(o.valor)))}</td>
                </tr>
              ))}
              <tr className="font-semibold">
                <td className="py-3 pr-4" colSpan={4}>Total</td>
                <td className="py-3 pr-4 text-right tabular-nums">{pesos(totalBorrador(p.renglones, b))}</td>
              </tr>
            </tbody>
          </table>
        </div>
        {p.renglones.length === 0 && <p className="mb-3 text-sm text-slate-500">No hay horas ni viajes en esas fechas.</p>}
        <button
          type="button"
          className={botonSecundario}
          onClick={() => poner({ otros: [...b.otros, { clave: crypto.randomUUID(), descripcion: '', cantidad: '1', valor: '' }] })}
        >
          Agregar otro renglón
        </button>
        <p className="mt-3 text-xs text-slate-500">
          El valor hora sale de Obras y tarifas; si lo cambia aquí, solo cambia en esta cuenta. El valor de cada recorrido se recuerda para la próxima.
        </p>
      </section>

      <section className="rounded-lg bg-white p-5 shadow-sm">
        <p className="text-sm">
          Combustible del periodo, solo como información: {p.combustible.tanqueos} tanqueos, {num(p.combustible.galones, 3)} galones,{' '}
          {pesos(p.combustible.valor)}; H&amp;N pagó {pesos(p.combustible.pagado_hyn)}.
          {p.combustible.sin_marcar > 0 && <span className="font-medium text-amber-800"> Falta marcar quién pagó {p.combustible.sin_marcar}.</span>}
        </p>
        <label className="mt-3 block text-sm">
          Notas (opcional)
          <textarea className={`${entrada} block w-full`} rows={2} maxLength={500} value={b.notas} onChange={(e) => poner({ notas: e.target.value })} />
        </label>
        <div className="mt-3 flex items-start gap-4">
          <p className="flex-1 text-xs text-slate-500">
            Al cerrarla, los valores quedan fijos y los reportes no se corrigen sin anularla. Si algo queda mal, se anula y se hace otra.
          </p>
          <button type="button" className={boton} disabled={crear.isPending} onClick={guardar}>
            {crear.isPending ? 'Cerrando…' : 'Cerrar la cuenta'}
          </button>
        </div>
        {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
      </section>
    </>
  );
}

/** HU-36: arma una cuenta de cobro con las horas y los viajes de una obra o una máquina. */
export function NuevaCuentaPage() {
  const [params] = useSearchParams();
  const f = filtrosGeneral(params);
  const problema = errorFiltros(f);
  const catalogos = useQuery({ queryKey: ['catalogos'], queryFn: traerCatalogos, staleTime: 5 * 60_000 });
  const cuentas = useQuery({ queryKey: ['cuentas'], queryFn: traerCuentas });
  // Mientras escribe los valores, nada se recalcula por debajo.
  const pendiente = useQuery({
    queryKey: ['por-cobrar', f],
    queryFn: () => traerPendiente(f),
    enabled: problema === null,
    staleTime: Infinity,
    gcTime: 0,
  });
  const alcance = [
    catalogos.data?.obras.find((o) => o.id === f.obra)?.etiqueta,
    catalogos.data?.equipos.find((e) => e.id === f.equipo)?.etiqueta,
  ].filter(Boolean).join(' · ');
  const fallo = pendiente.error ?? cuentas.error;

  return (
    <main className="space-y-4 p-6">
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex items-start gap-4">
          <div className="flex-1">
            <h2 className="text-base font-semibold">Nueva cuenta de cobro</h2>
            <p className="mt-1 text-sm text-slate-500">
              {[alcance, `Del ${fechaCorta(f.desde)} al ${fechaCorta(f.hasta)}`].filter(Boolean).join(' · ')}
            </p>
          </div>
          <Link to={`/general?${params.toString()}`} className={botonSecundario}>
            Cambiar obra o fechas
          </Link>
        </div>
      </section>
      {problema ? (
        <p className="text-sm text-slate-500">{problema}</p>
      ) : fallo ? (
        <p className="text-sm text-red-600">{fallo.message}</p>
      ) : pendiente.data && cuentas.data ? (
        <Formulario f={f} p={pendiente.data} cliente={sugerirCliente(cuentas.data, f, pendiente.data.contratista)} />
      ) : (
        <p className="text-sm text-slate-500">Buscando las horas y los viajes…</p>
      )}
    </main>
  );
}
