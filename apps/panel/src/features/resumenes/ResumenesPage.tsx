import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { FilaClic } from '../marco/Fila';
import { useOutletContext } from 'react-router';
import { Lista } from '../marco/Lista';
import { descargarLibro } from '../reportes/excel';
import { hoyColombia } from '../rendimiento/rendimiento';
import {
  DIAS,
  ejecutarResumen,
  filasDetalle,
  formatear,
  guardarCatalogo,
  guardarPreferencia,
  hojasExcel,
  mover,
  partirColumnas,
  semanaDe,
  sumarDias,
  textoPeriodo,
  totalesResumen,
  traerPreferencia,
  traerResumenes,
  type ModoSemana,
  type Preferencia,
  type Resumen,
} from './resumenes';
import { mensajeClaro } from '../../lib/errores';

const entrada = 'rounded-md border border-slate-300 px-2 py-1 text-sm';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';
const botonPrincipal = 'w-36 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';

/** Componente genérico: KPI + tabla + exportar, para cualquier fila de `resumenes`. */
function TarjetaResumen({ r, desde, hasta, diaInicio }: { r: Resumen; desde: string; hasta: string; diaInicio: number }) {
  const datos = useQuery({
    queryKey: ['resumen', r.clave, desde, hasta, diaInicio],
    queryFn: () => ejecutarResumen(r.clave, desde, hasta, diaInicio),
  });
  const [error, setError] = useState<string | null>(null);
  const filas = datos.data ?? [];
  const { visibles, detalle } = partirColumnas(r.columnas);
  const kpis = totalesResumen(visibles, filas);
  const [abiertas, setAbiertas] = useState<Set<number>>(new Set());
  const alternar = (i: number) =>
    setAbiertas((a) => {
      const b = new Set(a);
      if (b.has(i)) b.delete(i);
      else b.add(i);
      return b;
    });

  async function exportar() {
    setError(null);
    try {
      await descargarLibro(hojasExcel(r.nombre, r.columnas, filas), `${r.clave}_${desde}_${hasta}.xlsx`);
    } catch (e) {
      setError(mensajeClaro(e));
    }
  }

  return (
    <section className="rounded-lg bg-white p-5 shadow-sm">
      <div className="flex items-start gap-3">
        <div className="flex-1">
          <h2 className="text-base font-semibold">{r.nombre}</h2>
          {r.descripcion && <p className="text-sm text-slate-500">{r.descripcion}</p>}
        </div>
        <button type="button" className={`${botonSecundario} w-36`} disabled={filas.length === 0} onClick={exportar}>
          Exportar a Excel
        </button>
      </div>
      {error && <p className="mt-1 text-right text-sm text-red-600">{error}</p>}
      {datos.isPending ? (
        <p className="mt-3 text-sm text-slate-500">Calculando…</p>
      ) : datos.isError ? (
        <p className="mt-3 text-sm text-red-600">{datos.error.message}</p>
      ) : datos.data === null ? (
        <p className="mt-3 text-sm text-slate-500">Este resumen llega en el próximo sprint.</p>
      ) : (
        <>
          <div className="mt-3 flex flex-wrap gap-3">
            <div className="rounded-md bg-slate-50 px-3 py-2">
              <p className="text-xs text-slate-500">Filas</p>
              <p className="text-lg font-semibold">{filas.length}</p>
            </div>
            {kpis.map((k) => (
              <div key={k.campo} className="rounded-md bg-slate-50 px-3 py-2">
                <p className="text-xs text-slate-500">{k.titulo}</p>
                <p className="text-lg font-semibold">{formatear(k.valor, k.formato)}</p>
              </div>
            ))}
          </div>
          {filas.length === 0 ? (
            <p className="mt-3 text-sm text-slate-500">Nada que mostrar en este periodo.</p>
          ) : (
            <div className="mt-3 overflow-x-auto">
              <table className="w-full text-sm">
                <thead className="border-b text-left text-xs text-slate-500">
                  <tr>
                    {visibles.map((c) => (
                      <th key={c.campo} className={`py-2 pr-3 font-medium first:pl-3 ${c.formato === 'texto' ? '' : 'text-right'}`}>
                        {c.titulo}
                      </th>
                    ))}
                    {detalle && <th className="w-32 py-2 font-medium">{detalle.titulo}</th>}
                  </tr>
                </thead>
                <tbody>
                  {filas.map((f, i) => {
                    const alerta = visibles.some((c) => c.formato === 'alerta' && f[c.campo] === true);
                    const sub = detalle ? filasDetalle(f, detalle) : [];
                    const abierta = abiertas.has(i);
                    return (
                      <Fragment key={i}>
                        <FilaClic
                          abierta={abierta}
                          alAbrir={sub.length > 0 ? () => alternar(i) : undefined}
                          className={`border-b last:border-0 ${alerta ? 'bg-amber-50' : ''}`}
                        >
                          {visibles.map((c) => (
                            <td
                              key={c.campo}
                              className={`py-1.5 pr-3 first:pl-3 ${c.formato === 'texto' ? '' : 'text-right tabular-nums'} ${
                                c.formato === 'alerta' && f[c.campo] === true ? 'font-semibold text-amber-800' : ''
                              }`}
                            >
                              {formatear(f[c.campo], c.formato)}
                            </td>
                          ))}
                          {detalle && (
                            <td className="py-1.5">
                              <button
                                type="button"
                                aria-expanded={abierta}
                                aria-label={`${abierta ? 'Ocultar' : 'Ver'} ${detalle.titulo.toLowerCase()} de ${String(f[visibles[0]?.campo] ?? '')}`}
                                className={`${botonSecundario} w-28`}
                                disabled={sub.length === 0}
                                onClick={() => alternar(i)}
                              >
                                {abierta ? 'Ocultar' : `Ver (${sub.length})`}
                              </button>
                            </td>
                          )}
                        </FilaClic>
                        {detalle?.columnas && abierta && (
                          <tr className="border-b bg-slate-50">
                            <td colSpan={visibles.length + 1} className="px-3 py-2">
                              <table className="w-full text-sm">
                                <thead className="text-left text-xs text-slate-500">
                                  <tr>
                                    {detalle.columnas.map((c) => (
                                      <th key={c.campo} className="py-1 pr-3 font-medium">
                                        {c.titulo}
                                      </th>
                                    ))}
                                  </tr>
                                </thead>
                                <tbody>
                                  {sub.map((m, j) => (
                                    <tr key={j}>
                                      {detalle.columnas!.map((c) => (
                                        <td key={c.campo} className="py-1 pr-3">
                                          {formatear(m[c.campo], c.formato)}
                                        </td>
                                      ))}
                                    </tr>
                                  ))}
                                </tbody>
                              </table>
                            </td>
                          </tr>
                        )}
                      </Fragment>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </>
      )}
    </section>
  );
}

/** Activar, ocultar y ordenar el catálogo. */
function ElegirResumenes({ catalogo, cerrar }: { catalogo: Resumen[]; cerrar: () => void }) {
  const cliente = useQueryClient();
  const [lista, setLista] = useState(catalogo);
  const [error, setError] = useState<string | null>(null);
  const m = useMutation({
    mutationFn: () => guardarCatalogo(lista.map((r) => ({ clave: r.clave, activo: r.activo, orden: r.orden }))),
    onSuccess: () => (void cliente.invalidateQueries({ queryKey: ['resumenes'] }), cerrar()),
    onError: (e) => setError(e instanceof Error ? e.message : 'No se pudo guardar.'),
  });
  return (
    <section className="rounded-lg bg-white p-5 shadow-sm">
      <h2 className="text-base font-semibold">Elegir resúmenes</h2>
      <p className="text-sm text-slate-500">Marque los que quiere ver y ordénelos con las flechas.</p>
      <ul className="mt-3 divide-y rounded-md border">
        {lista.map((r, i) => (
          <li key={r.clave} className="flex items-center gap-3 px-3 py-2 text-sm">
            <input
              type="checkbox"
              aria-label={`Ver ${r.nombre}`}
              checked={r.activo}
              onChange={(e) => setLista(lista.map((x) => (x.clave === r.clave ? { ...x, activo: e.target.checked } : x)))}
            />
            <span className="flex-1">
              {r.nombre}
              {r.descripcion && <span className="block text-xs text-slate-500">{r.descripcion}</span>}
            </span>
            <button type="button" aria-label={`Subir ${r.nombre}`} className={`${botonSecundario} w-10`} disabled={i === 0} onClick={() => setLista(mover(lista, r.clave, -1))}>
              ↑
            </button>
            <button
              type="button"
              aria-label={`Bajar ${r.nombre}`}
              className={`${botonSecundario} w-10`}
              disabled={i === lista.length - 1}
              onClick={() => setLista(mover(lista, r.clave, 1))}
            >
              ↓
            </button>
          </li>
        ))}
      </ul>
      <div className="mt-3 flex justify-end gap-2">
        <button type="button" className={botonSecundario} onClick={cerrar}>
          Cancelar
        </button>
        <button type="button" className={botonPrincipal} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : 'Guardar'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </section>
  );
}

/** HU-29: la administradora elige qué resúmenes ver y cómo se corta la semana. */
export function ResumenesPage() {
  const yo = useOutletContext<{ id: string }>();
  const cliente = useQueryClient();
  const catalogo = useQuery({ queryKey: ['resumenes'], queryFn: traerResumenes });
  const pref = useQuery({ queryKey: ['preferencia-tablero'], queryFn: traerPreferencia });
  const [ancla, setAncla] = useState(hoyColombia());
  const [rango, setRango] = useState(() => ({ desde: sumarDias(hoyColombia(), -29), hasta: hoyColombia() }));
  const [eligiendo, setEligiendo] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const guardar = useMutation({
    mutationFn: (p: Preferencia) => guardarPreferencia(yo.id, p),
    onSuccess: () => void cliente.invalidateQueries({ queryKey: ['preferencia-tablero'] }),
    onError: (e) => setError(e instanceof Error ? e.message : 'No se pudo guardar.'),
  });

  const p = guardar.isPending && guardar.variables ? guardar.variables : (pref.data ?? { modo: 'calendario' as ModoSemana, diaInicio: 1 });
  const periodo = p.modo === 'rango' ? rango : semanaDe(ancla, p);
  const activos = (catalogo.data ?? []).filter((r) => r.activo);

  return (
    <main className="space-y-4 p-6">
      {eligiendo && catalogo.data && <ElegirResumenes catalogo={catalogo.data} cerrar={() => setEligiendo(false)} />}
      <section className="rounded-lg bg-white p-4 shadow-sm">
        <div className="flex items-end gap-4">
          <div className="flex flex-1 flex-wrap items-end gap-3">
            <label className="text-sm">
              Cómo ver la semana
              <Lista
                className={`${entrada} block`}
                value={p.modo}
                onChange={(e) => (setError(null), guardar.mutate({ ...p, modo: e.target.value as ModoSemana }))}
              >
                <option value="calendario">Lunes a domingo</option>
                <option value="dia_inicio">Con mi día de corte</option>
                <option value="rango">Rango libre de fechas</option>
              </Lista>
            </label>
            {p.modo === 'rango' ? (
              <>
                <label className="text-sm">
                  Desde
                  <input type="date" className={`${entrada} block`} value={rango.desde} onChange={(e) => e.target.value && setRango({ ...rango, desde: e.target.value })} />
                </label>
                <label className="text-sm">
                  Hasta
                  <input type="date" className={`${entrada} block`} value={rango.hasta} onChange={(e) => e.target.value && setRango({ ...rango, hasta: e.target.value })} />
                </label>
              </>
            ) : (
              <>
                {p.modo === 'dia_inicio' && (
                  <label className="text-sm">
                    La semana empieza el
                    <Lista
                      className={`${entrada} block`}
                      value={p.diaInicio}
                      onChange={(e) => (setError(null), guardar.mutate({ ...p, diaInicio: Number(e.target.value) }))}
                    >
                      {DIAS.map((d, i) => (
                        <option key={d} value={i + 1}>
                          {d}
                        </option>
                      ))}
                    </Lista>
                  </label>
                )}
                <div className="flex items-center gap-1 text-sm">
                  <button type="button" aria-label="Semana anterior" className={`${botonSecundario} w-10`} onClick={() => setAncla(sumarDias(ancla, -7))}>
                    ‹
                  </button>
                  <span className="w-36 text-center font-medium">{textoPeriodo(periodo.desde, periodo.hasta)}</span>
                  <button type="button" aria-label="Semana siguiente" className={`${botonSecundario} w-10`} onClick={() => setAncla(sumarDias(ancla, 7))}>
                    ›
                  </button>
                  <button type="button" className={`${botonSecundario} ml-1`} onClick={() => setAncla(hoyColombia())}>
                    Esta semana
                  </button>
                </div>
              </>
            )}
          </div>
          <button type="button" className={`${botonPrincipal} w-40`} disabled={eligiendo || !catalogo.data} onClick={() => setEligiendo(true)}>
            Elegir resúmenes
          </button>
        </div>
        {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
      </section>

      {catalogo.isPending || pref.isPending ? (
        <p className="text-sm text-slate-500">Cargando…</p>
      ) : catalogo.isError ? (
        <p className="text-sm text-red-600">No se pudieron cargar los resúmenes. Revise la conexión.</p>
      ) : activos.length === 0 ? (
        <p className="text-sm text-slate-500">No hay resúmenes activos. Toque Elegir resúmenes.</p>
      ) : (
        activos.map((r) => <TarjetaResumen key={r.clave} r={r} desde={periodo.desde} hasta={periodo.hasta} diaInicio={p.modo === 'calendario' ? 1 : p.diaInicio} />)
      )}
    </main>
  );
}
