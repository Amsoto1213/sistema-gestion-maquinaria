import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router';
import { errorFiltros, filtrosGeneral, type FiltrosGeneral } from '../general/consulta';
import { num, pesos } from '../rendimiento/rendimiento';
import { traerCatalogos } from '../reportes/consulta';
import { fechaCorta, textoRecibo } from '../reportes/formato';
import {
  armarCuenta,
  claveDe,
  crearCuenta,
  descripcionDe,
  leerCantidad,
  leerPesos,
  marcadoDe,
  marcadosAlAbrir,
  sePuedeCobrar,
  subtotal,
  sugerirCliente,
  totalBorrador,
  traerCuentas,
  traerPendiente,
  valorTexto,
  type Borrador,
  type Otro,
  type Pendiente,
  type PorCobrar,
  type ReportePendiente,
} from './cobros';

const entrada = 'rounded-md border border-slate-300 px-2 py-1 text-sm disabled:opacity-40';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50';
const boton = 'w-36 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';
const td = 'py-2 pr-4 align-top';

const LETRA = { horas: 'control', viajes: 'viaje', combustible: 'tanqueo' } as const;
const cantidadTexto = (r: Pendiente, n: number) =>
  r.tipo === 'horas' ? `${num(n, 1)} h` : r.tipo === 'combustible' ? `${num(n, 3)} gal` : `${n} ${n === 1 ? 'viaje' : 'viajes'}`;

/** Lo que ayuda a reconocer un reporte sin abrirlo. */
const datosDe = (r: Pendiente, d: ReportePendiente) =>
  [
    r.tipo === 'horas' && `De ${num(d.inicial ?? null, 1)} a ${num(d.final ?? null, 1)}`,
    r.tipo === 'horas' && d.standby && 'Standby',
    r.tipo === 'viajes' && d.material,
    r.tipo === 'viajes' && d.m3 && `${num(d.m3, 2)} m³`,
    r.tipo === 'combustible' && d.combustible,
    r.tipo === 'combustible' && (d.pagado_hyn == null ? 'Falta marcar quién lo pagó' : d.pagado_hyn ? 'Lo pagó H&N' : 'Por cobrar'),
    d.cuentas.length > 0 && `Ya va en la cuenta N.º ${d.cuentas.join(', ')}`,
  ].filter(Boolean).join(' · ');

/** Un renglón de la cuenta y, debajo, cada reporte con su casilla. */
function FilasRenglon({ r, b, marcar, ponerValor }: { r: Pendiente; b: Borrador; marcar: (ids: string[], si: boolean) => void; ponerValor: (v: string) => void }) {
  const [abierto, setAbierto] = useState(true);
  const { van, cantidad, valor } = marcadoDe(r, b);
  const texto = descripcionDe(r);
  const cobrables = r.detalle.filter((d) => sePuedeCobrar(r, d)).map((d) => d.id);
  const todos = cobrables.length > 0 && van.length === cobrables.length;
  return (
    <>
      <tr className="border-b">
        <td className={td}>
          <input
            type="checkbox"
            aria-label={`Cobrar ${texto}`}
            disabled={cobrables.length === 0}
            checked={todos}
            ref={(e) => { if (e) e.indeterminate = van.length > 0 && !todos; }}
            onChange={() => marcar(cobrables, !todos)}
          />
        </td>
        <td className={td}>
          {texto}
          <span className="block text-xs text-slate-500">
            {van.length} de {r.reportes} {r.reportes === 1 ? 'reporte' : 'reportes'} ·{' '}
            <button type="button" className="text-indigo-700 hover:underline" aria-expanded={abierto} aria-label={`${abierto ? 'Ocultar' : 'Ver'} los reportes de ${texto}`} onClick={() => setAbierto(!abierto)}>
              {abierto ? 'Ocultar' : 'Ver uno por uno'}
            </button>
          </span>
        </td>
        <td className={`${td} text-right tabular-nums`}>{van.length === 0 ? '—' : cantidadTexto(r, cantidad)}</td>
        <td className={td}>
          {r.tipo !== 'combustible' && (
            <input
              className={`${entrada} w-32 text-right`}
              inputMode="numeric"
              aria-label={`Valor unitario de ${texto}`}
              disabled={van.length === 0}
              value={valorTexto(r, b)}
              onChange={(e) => ponerValor(e.target.value)}
            />
          )}
        </td>
        <td className={`${td} text-right tabular-nums`}>{van.length === 0 ? '—' : pesos(valor)}</td>
      </tr>
      {abierto &&
        r.detalle.map((d) => {
          const va = b.marcados.has(d.id);
          const recibo = textoRecibo(LETRA[r.tipo], d);
          return (
            <tr key={d.id} className={`border-b border-slate-100 ${va ? '' : 'text-slate-500'}`}>
              <td className="py-1.5 pr-4" />
              <td className="py-1.5 pr-4">
                <label className="flex items-start gap-2">
                  <input type="checkbox" className="mt-0.5" disabled={!sePuedeCobrar(r, d)} checked={va} onChange={() => marcar([d.id], !va)} />
                  <span>
                    {fechaCorta(d.fecha)} · {recibo}
                    <span className="block text-xs text-slate-500">
                      {datosDe(r, d)}
                      {d.a_revisar && <span className="font-medium text-amber-800"> · A revisar</span>}
                      {!sePuedeCobrar(r, d) && <span className="font-medium text-amber-800"> · Sin precio: corríjalo en Reportes para cobrarlo</span>}
                    </span>
                  </span>
                </label>
              </td>
              <td className="py-1.5 pr-4 text-right align-top tabular-nums">{cantidadTexto(r, Number(d.cantidad))}</td>
              <td className="py-1.5 pr-4 text-right align-top tabular-nums">{r.tipo === 'combustible' && d.precio ? pesos(Number(d.precio)) : ''}</td>
              <td className="py-1.5 pr-4 text-right align-top tabular-nums">{r.tipo === 'combustible' && sePuedeCobrar(r, d) ? pesos(Number(d.valor)) : ''}</td>
            </tr>
          );
        })}
    </>
  );
}

function Formulario({ f, p, cliente }: { f: FiltrosGeneral; p: PorCobrar; cliente: { cobrar_a: string; nit: string } }) {
  const consultas = useQueryClient();
  const navegar = useNavigate();
  // Un solo identificador por cuenta: si la red falla y toca de nuevo, no se duplica.
  const [id] = useState(() => crypto.randomUUID());
  const [error, setError] = useState<string | null>(null);
  const [b, setB] = useState<Borrador>({
    ...cliente, notas: '', numero: String(p.siguiente), valores: {}, marcados: marcadosAlAbrir(p), otros: [],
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
  const pendientes = [...p.renglones, ...p.tanqueos];
  const dudosos = pendientes.flatMap((r) => r.detalle).filter((d) => d.a_revisar && b.marcados.has(d.id)).length;
  const marcar = (ids: string[], si: boolean) => {
    const marcados = new Set(b.marcados);
    for (const x of ids) if (si) marcados.add(x); else marcados.delete(x);
    poner({ marcados });
  };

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
              {pendientes.map((r) => (
                <FilasRenglon
                  key={claveDe(r)}
                  r={r}
                  b={b}
                  marcar={marcar}
                  ponerValor={(v) => poner({ valores: { ...b.valores, [claveDe(r)]: v } })}
                />
              ))}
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
                <td className="py-3 pr-4 text-right tabular-nums">{pesos(totalBorrador(pendientes, b))}</td>
              </tr>
            </tbody>
          </table>
        </div>
        {pendientes.length === 0 && <p className="mb-3 text-sm text-slate-500">No hay horas, viajes ni tanqueos en esas fechas.</p>}
        <button
          type="button"
          className={botonSecundario}
          onClick={() => poner({ otros: [...b.otros, { clave: crypto.randomUUID(), descripcion: '', cantidad: '1', valor: '' }] })}
        >
          Agregar otro renglón
        </button>
        <p className="mt-3 text-xs text-slate-500">
          El valor hora sale de Obras y tarifas; si lo cambia aquí, solo cambia en esta cuenta. El valor de cada recorrido se recuerda para la próxima. Cada tanqueo se cobra por su valor.
        </p>
      </section>

      <section className="rounded-lg bg-white p-5 shadow-sm">
        <p className="text-sm">
          Todo el combustible del periodo, solo como información: {p.combustible.tanqueos} tanqueos, {num(p.combustible.galones, 3)} galones,{' '}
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

/** HU-36: arma una cuenta de cobro con las horas, los viajes y los tanqueos de una obra o una máquina. */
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
        <p className="text-sm text-slate-500">Buscando los reportes…</p>
      )}
    </main>
  );
}
