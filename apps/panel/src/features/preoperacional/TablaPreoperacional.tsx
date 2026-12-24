import { Fragment, useState } from 'react';
import { useSearchParams } from 'react-router';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { DetalleEvidencias } from '../evidencias/DetalleEvidencias';
import { BotonDetalle, FilaClic } from '../marco/Fila';
import { ESTADOS, fechaCorta, horaColombia } from '../reportes/formato';
import type { PreoperacionalFila } from './consulta';
import { CONCEPTOS, esperaVobo, itemsMalos } from './formato';
import { VistoBueno } from './VistoBueno';

const lectura = (v: number | null) => (v === null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));

/** Preoperacionales con sus ítems en M (HU-08), del más reciente al más viejo. */
export function TablaPreoperacional({ filas, atenuada }: { filas: PreoperacionalFila[]; atenuada: boolean }) {
  // Desde Hoy se llega con ?abrir=<id>: ese reporte sale ya abierto.
  const [params] = useSearchParams();
  const [abierto, setAbierto] = useState<string | null>(params.get('abrir'));
  const alternarDetalle = (id: string) => setAbierto((a) => (a === id ? null : id));

  return (
    <table className="w-full text-left text-sm">
      <thead className="border-b bg-slate-50 text-slate-600">
        <tr>
          <th className="w-8 px-1 py-2" />
          {['Fecha', 'Obra', 'Equipo', 'Operador', 'Concepto', 'Ítems en M', 'Lectura inicial', 'Estado', 'Vo.Bo.', 'Recibido'].map((t) => (
            <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
          ))}
        </tr>
      </thead>
      <tbody className={atenuada ? 'opacity-50' : ''}>
        {filas.map((p) => {
          const malos = itemsMalos(p);
          const concepto = CONCEPTOS[p.concepto];
          return (
            <Fragment key={p.id}>
              <FilaClic abierta={abierto === p.id} alAbrir={() => alternarDetalle(p.id)} className="border-b last:border-0">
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
                  {p.vobo_en ? horaColombia(p.vobo_en) : esperaVobo(p) ? <span className="font-semibold text-amber-800">Pendiente</span> : '—'}
                  {p.autorizado_en && <p className="text-xs text-slate-500">Autorizó {horaColombia(p.autorizado_en)}</p>}
                </td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(p.recibido_en)}</td>
              </FilaClic>
              {abierto === p.id && (
                <tr className="border-b bg-slate-50">
                  <td />
                  <td colSpan={10} className="space-y-3 px-3 py-2">
                    {esperaVobo(p) && <VistoBueno id={p.id} />}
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
  );
}
