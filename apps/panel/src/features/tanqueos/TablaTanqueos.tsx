import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { Link, useSearchParams } from 'react-router';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { EvidenciasReporte } from '../evidencias/EvidenciasReporte';
import { BotonDetalle, FilaClic } from '../marco/Fila';
import { ESTADOS, fechaCorta, horaColombia, textoRecibo } from '../reportes/formato';
import { filtrosAUrl, type Filtros } from '../reportes/filtros';
import { horaTanqueo, marcarPago, textoDestino, textoPago, textoReceptor, totalesPago, traerTodoTanqueos, type TanqueoFila, type TotalPago } from './consulta';

const num = (v: number | null, dec = 1) => (v === null ? '—' : Number(v).toLocaleString('es-CO', { maximumFractionDigits: dec }));
const COLUMNAS = ['Fecha', 'Recibo', 'Obra', 'Equipo', 'Lectura', 'Combustible', 'Ciudad', 'Galones', 'Precio galón', 'Valor total', 'Quién pagó', 'Despachó', 'Recibió', 'Estado', 'Hora'];

const boton = 'w-28 shrink-0 rounded-md border border-slate-300 px-3 py-1 text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';

/** Totales de todo lo filtrado (no solo de la página), separados por quién pagó. */
function TotalesPago({ filtros }: { filtros: Filtros }) {
  const todos = useQuery({
    // Empieza por 'reportes' para refrescarse con cada corrección.
    queryKey: ['reportes', 'totales-pago', { ...filtros, pagina: 1 }],
    queryFn: async () => totalesPago(await traerTodoTanqueos({ ...filtros, pagina: 1 })),
  });
  if (todos.isPending) return <p className="text-slate-500">Calculando totales…</p>;
  if (todos.isError) return <p className="text-red-600">{todos.error.message || 'No se pudieron calcular los totales.'}</p>;
  const t = todos.data;
  const renglones: [string, TotalPago][] = [
    ['Pagado por H&N', t.hyn],
    ['Por cobrar', t.porCobrar],
    ['Sin marcar', t.sinMarcar],
    ['Total', t.total],
  ];
  return (
    <>
      <table className="text-left">
        <thead className="text-slate-600">
          <tr>
            {['Quién pagó', 'Tanqueos', 'Galones', 'Valor total'].map((x) => (
              <th key={x} className="pr-6 font-medium">{x}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {renglones.map(([nombre, g]) => (
            <tr key={nombre} className={nombre === 'Total' ? 'font-medium' : ''}>
              <td className="pr-6">{nombre}</td>
              <td className="pr-6 text-right">{g.tanqueos}</td>
              <td className="pr-6 text-right">{num(g.galones, 3)}</td>
              <td className="pr-6 text-right">${num(g.valor, 0)}</td>
            </tr>
          ))}
        </tbody>
      </table>
      {t.sinMarcar.tanqueos > 0 && (
        <p className="mt-1 text-amber-800">
          Falta marcar quién pagó {t.sinMarcar.tanqueos}.{' '}
          {filtros.pago !== 'sin_marcar' && (
            <Link className="underline" to={`/reportes?${filtrosAUrl({ ...filtros, pago: 'sin_marcar', pagina: 1 })}`}>Ver cuáles</Link>
          )}
        </p>
      )}
      <p className="mt-1 text-xs text-slate-500">
        Todo lo filtrado, sin anulados.
        {t.total.sinValor > 0 && ` ${t.total.sinValor} sin valor ni precio: no suman en pesos.`}
      </p>
    </>
  );
}

/** Tanqueos (HU-13) con firma de quien recibe y fotos en el detalle; quién pagó se marca de a varios (HU-32). */
export function TablaTanqueos({ filas, filtros, atenuada }: { filas: TanqueoFila[]; filtros: Filtros; atenuada: boolean }) {
  const cliente = useQueryClient();
  // Un pedido de corrección llega con ?abrir=<id>: ese reporte sale ya abierto.
  const [params] = useSearchParams();
  const [abierto, setAbierto] = useState<string | null>(params.get('abrir'));
  const alternarDetalle = (id: string) => setAbierto((a) => (a === id ? null : id));
  const [elegidos, setElegidos] = useState<ReadonlySet<string>>(new Set());
  const marcables = filas.filter((t) => t.estado !== 'anulado');
  const ids = marcables.filter((t) => elegidos.has(t.id)).map((t) => t.id);
  const todos = marcables.length > 0 && ids.length === marcables.length;

  const marcar = useMutation({
    mutationFn: (pagado: boolean | null) => marcarPago(ids, pagado),
    onSuccess: () => {
      setElegidos(new Set());
      void cliente.invalidateQueries({ queryKey: ['reportes'] });
      void cliente.invalidateQueries({ queryKey: ['cambios', 'tanqueos'] });
    },
  });
  const alternar = (id: string) => {
    marcar.reset();
    setElegidos((s) => {
      const n = new Set(s);
      if (!n.delete(id)) n.add(id);
      return n;
    });
  };

  return (
    <>
      <div className="flex items-start gap-4 border-b px-3 py-2 text-sm">
        <div className="flex-1">
          <TotalesPago filtros={filtros} />
        </div>
        <div className="flex shrink-0 flex-col items-end gap-1">
          <p className="text-slate-600">Marcar quién pagó ({ids.length})</p>
          <div className="flex gap-2">
            {([['H&N', true], ['Por cobrar', false], ['Sin marcar', null]] as const).map(([texto, v]) => (
              <button
                key={texto}
                type="button"
                className={boton}
                disabled={ids.length === 0 || marcar.isPending || atenuada}
                onClick={() => marcar.mutate(v)}
              >
                {texto}
              </button>
            ))}
          </div>
          <p className={marcar.isError ? 'text-red-600' : 'text-slate-500'}>
            {marcar.isError
              ? marcar.error.message
              : marcar.isSuccess
                ? marcar.data === 1 ? '1 tanqueo cambió.' : `${marcar.data} tanqueos cambiaron.`
                : 'Elija los tanqueos en la lista.'}
          </p>
        </div>
      </div>
      <table className="w-full text-left text-sm">
        <thead className="border-b bg-slate-50 text-slate-600">
          <tr>
            <th className="w-8 px-3 py-2">
              <input
                type="checkbox"
                aria-label="Elegir todos los de esta página"
                checked={todos}
                disabled={marcables.length === 0}
                onChange={() => {
                  marcar.reset();
                  setElegidos(todos ? new Set() : new Set(marcables.map((t) => t.id)));
                }}
              />
            </th>
            <th className="w-8 px-3 py-2" />
            {COLUMNAS.map((t) => (
              <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
            ))}
          </tr>
        </thead>
        <tbody className={atenuada ? 'opacity-50' : ''}>
          {filas.map((t) => (
            <Fragment key={t.id}>
              <FilaClic abierta={abierto === t.id} alAbrir={() => alternarDetalle(t.id)} className="border-b last:border-0">
                <td className="px-3 py-2" data-sin-clic>
                  <input
                    type="checkbox"
                    aria-label={`Elegir el tanqueo de ${textoDestino(t)} del ${fechaCorta(t.fecha)}`}
                    checked={elegidos.has(t.id) && t.estado !== 'anulado'}
                    disabled={t.estado === 'anulado'}
                    onChange={() => alternar(t.id)}
                  />
                </td>
                <td className="px-3 py-2">
                  <BotonDetalle abierto={abierto === t.id} alternar={() => alternarDetalle(t.id)} />
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(t.fecha)}</td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-600">{textoRecibo('tanqueo', t)}</td>
                <td className="px-3 py-2">{t.obra?.nombre ?? '—'}</td>
                <td className="px-3 py-2 whitespace-nowrap" title={t.equipo?.tipo}>{textoDestino(t)}</td>
                <td className="px-3 py-2 text-right">
                  {num(t.lectura)} {t.lectura !== null && t.equipo && t.equipo.unidad !== 'ninguna' && t.equipo?.unidad}
                </td>
                <td className="px-3 py-2">{t.combustible === 'gasolina' ? 'Gasolina' : 'ACPM'}</td>
                <td className="px-3 py-2">{t.ciudad ?? '—'}</td>
                <td className="px-3 py-2 text-right">{num(t.galones, 3)}</td>
                <td className="px-3 py-2 text-right">{t.precio_galon === null ? '—' : `$${num(t.precio_galon, 0)}`}</td>
                <td className="px-3 py-2 text-right">{t.valor_cop === null ? '—' : `$${num(t.valor_cop, 0)}`}</td>
                <td className="px-3 py-2 whitespace-nowrap">
                  <span className={t.pagado_hyn === null && t.estado !== 'anulado' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}>
                    {textoPago(t.pagado_hyn)}
                  </span>
                </td>
                <td className="px-3 py-2">
                  {t.despachador?.nombre}
                  {t.hecho_por && <p className="text-xs text-slate-500">Lo hizo {t.hecho_por.nombre} en el panel</p>}
                </td>
                <td className="px-3 py-2">{textoReceptor(t)}</td>
                <td className="px-3 py-2 whitespace-nowrap">
                  <span
                    title={t.motivo_revision ?? undefined}
                    className={t.estado === 'a_revisar' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}
                  >
                    {ESTADOS[t.estado] ?? t.estado}
                  </span>
                  {t.motivo_revision && <p className="mt-1 max-w-48 whitespace-normal text-xs text-slate-500">{t.motivo_revision}</p>}
                </td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(horaTanqueo(t)) || 'Sin hora'}</td>
              </FilaClic>
              {abierto === t.id && (
                <tr className="border-b bg-slate-50">
                  <td colSpan={2} />
                  <td colSpan={COLUMNAS.length} className="space-y-3 px-3 py-3">
                    <EvidenciasReporte
                      tabla="tanqueos"
                      reporte={t}
                      rotuloReporta="Quien despachó"
                      reporta={t.despachador?.nombre ?? ''}
                      recibe={(t.entregado_a_nombre ?? t.receptor?.nombre ?? '').replace('(sin firma de quien recibe)', '').trim()}
                    />
                    <CorreccionReporte
                      tabla="tanqueos"
                      reporte={{ ...t, entregado_a_nombre: t.entregado_a_nombre ?? t.receptor?.nombre ?? null }}
                    />
                  </td>
                </tr>
              )}
            </Fragment>
          ))}
        </tbody>
      </table>
    </>
  );
}
