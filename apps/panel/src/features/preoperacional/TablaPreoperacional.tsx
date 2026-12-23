import { useMutation, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { useSearchParams } from 'react-router';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { resultadoDeError, type Resultado } from '../firma/firma';
import { DetalleEvidencias } from '../evidencias/DetalleEvidencias';
import { MensajeResultado } from '../firma/Resultado';
import { BotonDetalle, FilaClic } from '../marco/Fila';
import { ESTADOS, fechaCorta, horaColombia } from '../reportes/formato';
import { darVobo, type PreoperacionalFila } from './consulta';
import { CONCEPTOS, horaLocalAIso, itemsMalos, ordenarParaVobo } from './formato';

const lectura = (v: number | null) => (v === null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));

/**
 * Preoperacionales con sus ítems en M y Vo.Bo. en lote (HU-08). Los
 * pendientes van primero y, entre ellos, NO APTO y RESTR. antes que APTO.
 */
export function TablaPreoperacional({ filas, atenuada }: { filas: PreoperacionalFila[]; atenuada: boolean }) {
  const cliente = useQueryClient();
  const [seleccion, setSeleccion] = useState<Set<string>>(new Set());
  // Desde Hoy se llega con ?abrir=<id>: ese reporte sale ya abierto.
  const [params] = useSearchParams();
  const [abierto, setAbierto] = useState<string | null>(params.get('abrir'));
  const alternarDetalle = (id: string) => setAbierto((a) => (a === id ? null : id));
  const [autorizado, setAutorizado] = useState('');
  const [mensaje, setMensaje] = useState<Resultado | null>(null);

  const ordenadas = ordenarParaVobo(filas);
  const pendientes = ordenadas.filter((p) => p.vobo_en === null && p.estado !== 'anulado');
  const seleccionados = pendientes.filter((p) => seleccion.has(p.id));
  const hayRestr = seleccionados.some((p) => p.concepto === 'RESTR');

  const vobo = useMutation({
    mutationFn: () => darVobo(seleccionados.map((p) => p.id), hayRestr ? horaLocalAIso(autorizado) : undefined),
    onSuccess: (n) => {
      setMensaje({ ok: true, texto: n === 1 ? 'Vo.Bo. dado a 1 preoperacional.' : `Vo.Bo. dado a ${n} preoperacionales.` });
      setSeleccion(new Set());
      setAutorizado('');
      void cliente.invalidateQueries({ queryKey: ['reportes'] });
    },
    onError: (e) => setMensaje(resultadoDeError(e, 'No se pudo dar el Vo.Bo.')),
  });

  function alternar(id: string) {
    setMensaje(null);
    setSeleccion((s) => {
      const n = new Set(s);
      if (n.has(id)) n.delete(id);
      else n.add(id);
      return n;
    });
  }

  const todosMarcados = pendientes.length > 0 && seleccionados.length === pendientes.length;

  return (
    <>
      <div className="flex flex-wrap items-center gap-3 border-b px-3 py-2 text-sm">
        <span className="text-slate-600">
          {pendientes.length === 0 ? 'Nada pendiente de Vo.Bo. en esta página.' : pendientes.length === 1 ? '1 pendiente de Vo.Bo. en esta página.' : `${pendientes.length} pendientes de Vo.Bo. en esta página.`}
        </span>
        {hayRestr && (
          <label className="flex items-center gap-2">
            <span className="text-slate-600">Autorizó por teléfono a las</span>
            <input
              type="datetime-local"
              value={autorizado}
              onChange={(e) => setAutorizado(e.target.value)}
              className="rounded-md border border-slate-300 px-2 py-1"
            />
            <span className="text-xs text-slate-500">(opcional, hora de Colombia)</span>
          </label>
        )}
        <button
          type="button"
          disabled={seleccionados.length === 0 || vobo.isPending}
          onClick={() => vobo.mutate()}
          className="ml-auto rounded-md bg-indigo-700 not-disabled:hover:bg-indigo-500 px-4 py-1.5 text-white disabled:opacity-40"
        >
          {vobo.isPending ? 'Guardando…' : `Dar Vo.Bo. (${seleccionados.length})`}
        </button>
        <MensajeResultado resultado={mensaje} />
      </div>
      <table className="w-full text-left text-sm">
        <thead className="border-b bg-slate-50 text-slate-600">
          <tr>
            <th className="px-3 py-2">
              <input
                type="checkbox"
                aria-label="Marcar todos los pendientes"
                checked={todosMarcados}
                disabled={pendientes.length === 0}
                onChange={() => setSeleccion(todosMarcados ? new Set() : new Set(pendientes.map((p) => p.id)))}
              />
            </th>
            <th className="w-8 px-1 py-2" />
            {['Fecha', 'Obra', 'Equipo', 'Operador', 'Concepto', 'Ítems en M', 'Lectura inicial', 'Estado', 'Vo.Bo.', 'Recibido'].map((t) => (
              <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
            ))}
          </tr>
        </thead>
        <tbody className={atenuada ? 'opacity-50' : ''}>
          {ordenadas.map((p) => {
            const malos = itemsMalos(p);
            const concepto = CONCEPTOS[p.concepto];
            const pendiente = p.vobo_en === null && p.estado !== 'anulado';
            return (
              <Fragment key={p.id}>
                <FilaClic abierta={abierto === p.id} alAbrir={() => alternarDetalle(p.id)} className="border-b last:border-0">
                  <td className="px-3 py-2" data-sin-clic>
                    {pendiente && (
                      <input
                        type="checkbox"
                        aria-label={`Marcar ${p.equipo?.codigo ?? ''} del ${fechaCorta(p.fecha)}`}
                        checked={seleccion.has(p.id)}
                        onChange={() => alternar(p.id)}
                      />
                    )}
                  </td>
                  <td className="px-1 py-2">
                    <BotonDetalle abierto={abierto === p.id} alternar={() => alternarDetalle(p.id)} />
                  </td>
                  <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(p.fecha)}</td>
                  <td className="px-3 py-2">{p.obra?.nombre ?? '—'}</td>
                  <td className="px-3 py-2 whitespace-nowrap" title={p.equipo?.tipo}>{p.equipo?.codigo}</td>
                  <td className="px-3 py-2">{p.operador?.nombre}</td>
                  <td className="px-3 py-2">
                    <span className={`rounded px-2 py-0.5 text-xs font-semibold whitespace-nowrap ${concepto?.clase ?? ''}`}>
                      {concepto?.etiqueta ?? p.concepto}
                    </span>
                  </td>
                  <td className="px-3 py-2">
                    {malos.length === 0 ? '—' : `${malos.length} ${malos.length === 1 ? 'ítem' : 'ítems'}`}
                    {malos.some((m) => m.critico) && ' (crítico)'}
                  </td>
                  <td className="px-3 py-2 text-right whitespace-nowrap">
                    {lectura(p.lectura_inicial)} {p.lectura_inicial !== null && p.equipo?.unidad}
                    {p.lectura_corregida && (
                      <p className="text-xs text-amber-700">corregida (esperada {lectura(p.lectura_esperada)})</p>
                    )}
                  </td>
                  <td className="px-3 py-2 whitespace-nowrap">
                    <span className={p.estado === 'a_revisar' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}>
                      {ESTADOS[p.estado] ?? p.estado}
                    </span>
                    {p.motivo_revision && <p className="mt-1 max-w-48 whitespace-normal text-xs text-slate-500">{p.motivo_revision}</p>}
                  </td>
                  <td className="px-3 py-2 whitespace-nowrap">
                    {p.vobo_en ? horaColombia(p.vobo_en) : 'Pendiente'}
                    {p.autorizado_en && <p className="text-xs text-slate-500">Autorizó {horaColombia(p.autorizado_en)}</p>}
                  </td>
                  <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(p.recibido_en)}</td>
                </FilaClic>
                {abierto === p.id && (
                  <tr className="border-b bg-slate-50">
                    <td colSpan={2} />
                    <td colSpan={10} className="space-y-3 px-3 py-2">
                      <DetalleEvidencias reporteClientId={p.client_id} malos={malos} />
                      <CorreccionReporte tabla="preoperacionales" reporte={p} />
                    </td>
                  </tr>
                )}
              </Fragment>
            );
          })}
        </tbody>
      </table>
    </>
  );
}
