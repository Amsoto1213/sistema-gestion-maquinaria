import { useMutation, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { resultadoDeError, type Resultado } from '../firma/firma';
import { MensajeResultado } from '../firma/Resultado';
import { firmarReportes, type ReporteDiarioFila } from './consulta';
import { ESTADOS, fechaCorta, horaColombia, textoActividad, textoNovedades } from './formato';

const lectura = (v: number | null) => (v === null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));

/** Controles diarios con firma en lote de la administradora. */
export function TablaControlDiario({ filas, atenuada }: { filas: ReporteDiarioFila[]; atenuada: boolean }) {
  const cliente = useQueryClient();
  const [seleccion, setSeleccion] = useState<Set<string>>(new Set());
  const [mensaje, setMensaje] = useState<Resultado | null>(null);
  const [abierto, setAbierto] = useState<string | null>(null);

  const pendientes = filas.filter((r) => r.firmado_en === null && r.estado !== 'anulado');
  const seleccionados = pendientes.filter((r) => seleccion.has(r.id));
  const todosMarcados = pendientes.length > 0 && seleccionados.length === pendientes.length;

  const firmar = useMutation({
    mutationFn: () => firmarReportes(seleccionados.map((r) => r.id)),
    onSuccess: (n) => {
      setMensaje({ ok: true, texto: n === 1 ? '1 control firmado.' : `${n} controles firmados.` });
      setSeleccion(new Set());
      void cliente.invalidateQueries({ queryKey: ['reportes'] });
    },
    onError: (e) => setMensaje(resultadoDeError(e, 'No se pudieron firmar los controles.')),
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

  return (
    <>
      <div className="flex flex-wrap items-center gap-3 border-b px-3 py-2 text-sm">
        <span className="text-slate-600">
          {pendientes.length === 0 ? 'Nada pendiente de firma en esta página.' : pendientes.length === 1 ? '1 pendiente de firma en esta página.' : `${pendientes.length} pendientes de firma en esta página.`}
        </span>
        <button
          type="button"
          disabled={seleccionados.length === 0 || firmar.isPending}
          onClick={() => firmar.mutate()}
          className="ml-auto rounded-md bg-indigo-700 px-4 py-1.5 text-white hover:bg-indigo-600 disabled:opacity-40"
        >
          {firmar.isPending ? 'Firmando…' : `Firmar (${seleccionados.length})`}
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
                onChange={() => setSeleccion(todosMarcados ? new Set() : new Set(pendientes.map((r) => r.id)))}
              />
            </th>
            <th className="w-8 px-1 py-2" />
            {['Fecha', 'Recibo', 'Obra', 'Equipo', 'Operador', 'Inicial', 'Final', 'Trabajado', 'Standby', 'Actividad', 'Novedades', 'Observaciones', 'Estado', 'Firma', 'Recibido'].map((t) => (
              <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
            ))}
          </tr>
        </thead>
        <tbody className={atenuada ? 'opacity-50' : ''}>
          {filas.map((r) => {
            const pendiente = r.firmado_en === null && r.estado !== 'anulado';
            return (
              <Fragment key={r.id}>
              <tr className="border-b last:border-0 hover:bg-slate-50">
                <td className="px-3 py-2">
                  {pendiente && (
                    <input
                      type="checkbox"
                      aria-label={`Marcar ${r.equipo?.codigo ?? ''} del ${fechaCorta(r.fecha)}`}
                      checked={seleccion.has(r.id)}
                      onChange={() => alternar(r.id)}
                    />
                  )}
                </td>
                <td className="px-1 py-2">
                  <button
                    type="button"
                    onClick={() => setAbierto(abierto === r.id ? null : r.id)}
                    aria-label={abierto === r.id ? 'Cerrar detalle' : 'Corregir o anular'}
                    className="w-6 rounded text-slate-500 hover:bg-slate-200"
                  >
                    {abierto === r.id ? '−' : '+'}
                  </button>
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(r.fecha)}</td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-600">{r.recibo ?? '—'}</td>
                <td className="px-3 py-2" title={r.obra?.responsable ? `Responsable: ${r.obra.responsable}` : undefined}>
                  {r.obra?.nombre ?? '—'}
                </td>
                <td className="px-3 py-2 whitespace-nowrap" title={r.equipo?.tipo}>{r.equipo?.codigo}</td>
                <td className="px-3 py-2">{r.operador?.nombre}</td>
                <td className="px-3 py-2 text-right">{lectura(r.lectura_inicial)}</td>
                <td className="px-3 py-2 text-right">{lectura(r.lectura_final)}</td>
                <td className="px-3 py-2 text-right">
                  {lectura(r.trabajado)} {r.trabajado !== null && r.equipo?.unidad}
                </td>
                <td className="px-3 py-2">{r.hubo_standby ? 'Sí' : 'No'}</td>
                <td className="px-3 py-2">{textoActividad(r.actividad, r.actividad_otra) || '—'}</td>
                <td className="px-3 py-2">{textoNovedades(r.novedades, r.novedad_otro) || '—'}</td>
                {/* Una línea para no estirar la fila; el texto completo al pasar el mouse y en el Excel. */}
                <td className="max-w-56 truncate px-3 py-2" title={r.observaciones ?? undefined}>
                  {r.observaciones || '—'}
                </td>
                <td className="px-3 py-2 whitespace-nowrap">
                  <span
                    title={r.motivo_revision ?? undefined}
                    className={r.estado === 'a_revisar' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}
                  >
                    {ESTADOS[r.estado] ?? r.estado}
                  </span>
                  {r.motivo_revision && <p className="mt-1 max-w-48 text-xs text-slate-500">{r.motivo_revision}</p>}
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{r.firmado_en ? horaColombia(r.firmado_en) : 'Pendiente'}</td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(r.recibido_en)}</td>
              </tr>
              {abierto === r.id && (
                <tr className="border-b bg-slate-50">
                  <td colSpan={2} />
                  <td colSpan={15} className="px-3 py-3">
                    <CorreccionReporte tabla="reportes_diarios" reporte={r} />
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
