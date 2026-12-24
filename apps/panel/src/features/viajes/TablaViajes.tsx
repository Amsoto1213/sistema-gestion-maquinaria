import { useQuery } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { useSearchParams } from 'react-router';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { EvidenciasReporte } from '../evidencias/EvidenciasReporte';
import { BotonDetalle, FilaClic } from '../marco/Fila';
import type { Filtros } from '../reportes/filtros';
import { ESTADOS, fechaCorta, horaColombia, textoRecibo } from '../reportes/formato';
import { traerResumenViajes, type ViajeFila } from './consulta';
import { horaSola, m3Texto, textoMaterial } from './formato';

const COLUMNAS = ['Fecha', 'Recibo', 'Obra', 'Volqueta', 'Conductor', 'Material', 'm³', 'Cargue', 'Descargue', 'Recibió', 'Estado', 'Recibido'];

/** Viajes de volqueta (HU-15): resumen del día por conductor y obra, y el detalle de cada viaje. */
export function TablaViajes({ filas, filtros, atenuada }: { filas: ViajeFila[]; filtros: Filtros; atenuada: boolean }) {
  // Un pedido de corrección llega con ?abrir=<id>: ese reporte sale ya abierto.
  const [params] = useSearchParams();
  const [abierto, setAbierto] = useState<string | null>(params.get('abrir'));
  const alternarDetalle = (id: string) => setAbierto((a) => (a === id ? null : id));
  // El resumen es de todo lo filtrado: cambiar de página no lo vuelve a pedir.
  const resumen = useQuery({
    queryKey: ['resumen-viajes', { ...filtros, pagina: 1 }],
    queryFn: () => traerResumenViajes(filtros),
  });

  return (
    <>
      <div className="border-b px-3 py-2 text-sm">
        <p className="mb-1 font-medium text-slate-700">Resumen por día</p>
        {resumen.isError ? (
          <p className="text-red-600">No se pudo cargar el resumen.</p>
        ) : resumen.isPending ? (
          <p className="text-slate-500">Cargando…</p>
        ) : (
          <table className="text-left">
            <thead className="text-slate-600">
              <tr>
                {['Fecha', 'Conductor', 'Obra', 'Viajes', 'm³'].map((t) => (
                  <th key={t} className="pr-6 font-medium">{t}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {resumen.data.slice(0, 31).map((r) => (
                <tr key={`${r.fecha}|${r.conductor}|${r.obra}`}>
                  <td className="pr-6 whitespace-nowrap">{fechaCorta(r.fecha)}</td>
                  <td className="pr-6">{r.conductor}</td>
                  <td className="pr-6">{r.obra}</td>
                  <td className="pr-6 text-right">{r.viajes}</td>
                  <td className="pr-6 text-right">{m3Texto(r.m3)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
      <table className="w-full text-left text-sm">
        <thead className="border-b bg-slate-50 text-slate-600">
          <tr>
            <th className="w-8 px-3 py-2" />
            {COLUMNAS.map((t) => (
              <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
            ))}
          </tr>
        </thead>
        <tbody className={atenuada ? 'opacity-50' : ''}>
          {filas.map((v) => (
            <Fragment key={v.id}>
              <FilaClic abierta={abierto === v.id} alAbrir={() => alternarDetalle(v.id)} className="border-b last:border-0">
                <td className="px-3 py-2">
                  <BotonDetalle abierto={abierto === v.id} alternar={() => alternarDetalle(v.id)} />
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(v.fecha)}</td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-600">{textoRecibo('viaje', v)}</td>
                <td className="px-3 py-2">{v.obra?.nombre ?? '—'}</td>
                <td className="px-3 py-2 whitespace-nowrap" title={v.equipo?.placa ?? undefined}>{v.equipo?.codigo}</td>
                <td className="px-3 py-2">
                  {v.conductor?.nombre}
                  {v.hecho_por && <p className="text-xs text-slate-500">Lo hizo {v.hecho_por.nombre} en el panel</p>}
                </td>
                <td className="px-3 py-2">{textoMaterial(v)}</td>
                <td className="px-3 py-2 text-right">{m3Texto(Number(v.m3))}</td>
                <td className="px-3 py-2 whitespace-nowrap">{horaSola(v.hora_cargue)}</td>
                <td className="px-3 py-2 whitespace-nowrap">{horaSola(v.hora_descargue)}</td>
                <td className="px-3 py-2">{v.receptor_nombre ?? '—'}</td>
                <td className="px-3 py-2 whitespace-nowrap">
                  <span
                    title={v.motivo_revision ?? undefined}
                    className={v.estado === 'a_revisar' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}
                  >
                    {ESTADOS[v.estado] ?? v.estado}
                  </span>
                  {v.motivo_revision && <p className="mt-1 max-w-48 whitespace-normal text-xs text-slate-500">{v.motivo_revision}</p>}
                </td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(v.recibido_en)}</td>
              </FilaClic>
              {abierto === v.id && (
                <tr className="border-b bg-slate-50">
                  <td />
                  <td colSpan={COLUMNAS.length} className="space-y-2 px-3 py-3 text-sm">
                    <p className="text-slate-700">
                      Cantera: {v.cantera || '—'} · Remisión en papel: {v.recibo || '—'} · Cargue en: {v.punto_cargue || '—'} · Descargue en: {v.punto_descargue || '—'}
                    </p>
                    {v.observaciones && <p className="text-slate-700">Observaciones: {v.observaciones}</p>}
                    <EvidenciasReporte
                      tabla="viajes_material"
                      reporte={v}
                      rotuloReporta="Conductor"
                      reporta={v.conductor?.nombre ?? ''}
                      recibe={v.receptor_nombre ?? ''}
                    />
                    <CorreccionReporte tabla="viajes_material" reporte={v} />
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
