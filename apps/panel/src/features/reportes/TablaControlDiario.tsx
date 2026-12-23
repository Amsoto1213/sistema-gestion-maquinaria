import { Fragment, useState } from 'react';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { FirmasControl } from '../evidencias/FirmasControl';
import type { ReporteDiarioFila } from './consulta';
import { ESTADOS, faltaFirmaObra, fechaCorta, horaColombia, textoActividad, textoNovedades, textoRecibo } from './formato';

const lectura = (v: number | null) => (v === null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));

/** Controles diarios. Los firman en el celular el operario y el representante de la obra (HU-37). */
export function TablaControlDiario({ filas, atenuada }: { filas: ReporteDiarioFila[]; atenuada: boolean }) {
  const [abierto, setAbierto] = useState<string | null>(null);
  const sinFirma = filas.filter(faltaFirmaObra).length;

  return (
    <>
      <p className="border-b px-3 py-2 text-sm text-slate-600">
        {sinFirma === 0
          ? 'Todos los de esta página tienen la firma de la obra.'
          : sinFirma === 1
            ? '1 sin la firma de la obra en esta página. El operador la pide desde su celular.'
            : `${sinFirma} sin la firma de la obra en esta página. Los operadores la piden desde su celular.`}
      </p>
      <table className="w-full text-left text-sm">
        <thead className="border-b bg-slate-50 text-slate-600">
          <tr>
            <th className="w-8 px-1 py-2" />
            {['Fecha', 'Recibo', 'Obra', 'Equipo', 'Operador', 'Inicial', 'Final', 'Trabajado', 'Standby', 'Actividad', 'Novedades', 'Observaciones', 'Estado', 'Firma de la obra', 'Recibido'].map((t) => (
              <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
            ))}
          </tr>
        </thead>
        <tbody className={atenuada ? 'opacity-50' : ''}>
          {filas.map((r) => (
              <Fragment key={r.id}>
              <tr className="border-b last:border-0 hover:bg-slate-50">
                <td className="px-1 py-2">
                  <button
                    type="button"
                    onClick={() => setAbierto(abierto === r.id ? null : r.id)}
                    aria-label={abierto === r.id ? 'Cerrar detalle' : 'Ver firmas, corregir o anular'}
                    className="w-6 rounded text-slate-500 hover:bg-slate-200"
                  >
                    {abierto === r.id ? '−' : '+'}
                  </button>
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(r.fecha)}</td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-600">{textoRecibo('control', r)}</td>
                <td className="px-3 py-2" title={r.obra?.responsable ? `Responsable: ${r.obra.responsable}` : undefined}>
                  {r.obra?.nombre ?? '—'}
                </td>
                <td className="px-3 py-2 whitespace-nowrap" title={r.equipo?.tipo}>{r.equipo?.codigo}</td>
                <td className="px-3 py-2">
                  {r.operador?.nombre}
                  {r.hecho_por && <p className="text-xs text-slate-500">Lo hizo {r.hecho_por.nombre} en el panel</p>}
                </td>
                <td className="px-3 py-2 text-right">{lectura(r.lectura_inicial)}</td>
                <td className="px-3 py-2 text-right">{lectura(r.lectura_final)}</td>
                <td className="px-3 py-2 text-right">
                  {lectura(r.trabajado)} {r.trabajado !== null && r.equipo?.unidad}
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{r.hubo_standby ? 'Sí' : 'No'}</td>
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
                <td className="px-3 py-2 whitespace-nowrap">
                  {r.representante_firmado_en ? (
                    <>
                      {r.representante_nombre}
                      <p className="text-xs text-slate-500">{horaColombia(r.representante_firmado_en)}</p>
                    </>
                  ) : faltaFirmaObra(r) ? 'Sin firma' : '—'}
                </td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(r.recibido_en)}</td>
              </tr>
              {abierto === r.id && (
                <tr className="border-b bg-slate-50">
                  <td />
                  <td colSpan={15} className="space-y-3 px-3 py-3">
                    <FirmasControl reporte={r} />
                    <CorreccionReporte tabla="reportes_diarios" reporte={r} />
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
