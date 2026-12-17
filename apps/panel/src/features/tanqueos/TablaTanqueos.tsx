import { Fragment, useState } from 'react';
import { CorreccionReporte } from '../correcciones/CorreccionReporte';
import { EvidenciasReporte } from '../evidencias/EvidenciasReporte';
import { ESTADOS, fechaCorta, horaColombia } from '../reportes/formato';
import { textoReceptor, type TanqueoFila } from './consulta';

const num = (v: number | null, dec = 1) => (v === null ? '—' : Number(v).toLocaleString('es-CO', { maximumFractionDigits: dec }));
const COLUMNAS = ['Fecha', 'Recibo', 'Obra', 'Equipo', 'Lectura', 'Combustible', 'Galones', 'Precio galón', 'Valor', 'Despachó', 'Recibió', 'Estado', 'Hora'];

/** Tanqueos (HU-13) con firma de quien recibe y fotos en el detalle. */
export function TablaTanqueos({ filas, atenuada }: { filas: TanqueoFila[]; atenuada: boolean }) {
  const [abierto, setAbierto] = useState<string | null>(null);
  const galones = filas.filter((t) => t.estado !== 'anulado').reduce((s, t) => s + Number(t.galones), 0);
  return (
    <>
      <p className="border-b px-3 py-2 text-sm text-slate-600">
        {num(galones, 3)} galones en esta página (sin anulados).
      </p>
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
          {filas.map((t) => (
            <Fragment key={t.id}>
              <tr className="border-b last:border-0 hover:bg-slate-50">
                <td className="px-3 py-2">
                  <button
                    type="button"
                    onClick={() => setAbierto(abierto === t.id ? null : t.id)}
                    aria-label={abierto === t.id ? 'Cerrar detalle' : 'Ver detalle'}
                    className="w-6 rounded text-slate-500 hover:bg-slate-200"
                  >
                    {abierto === t.id ? '−' : '+'}
                  </button>
                </td>
                <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(t.fecha)}</td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-600">{t.recibo ?? '—'}</td>
                <td className="px-3 py-2">{t.obra?.nombre ?? '—'}</td>
                <td className="px-3 py-2 whitespace-nowrap" title={t.equipo?.tipo}>{t.equipo?.codigo}</td>
                <td className="px-3 py-2 text-right">
                  {num(t.lectura)} {t.lectura !== null && t.equipo?.unidad !== 'ninguna' && t.equipo?.unidad}
                </td>
                <td className="px-3 py-2">{t.combustible === 'gasolina' ? 'Gasolina' : 'ACPM'}</td>
                <td className="px-3 py-2 text-right">{num(t.galones, 3)}</td>
                <td className="px-3 py-2 text-right">{t.precio_galon === null ? '—' : `$${num(t.precio_galon, 0)}`}</td>
                <td className="px-3 py-2 text-right">{t.valor_cop === null ? '—' : `$${num(t.valor_cop, 0)}`}</td>
                <td className="px-3 py-2">{t.despachador?.nombre}</td>
                <td className="px-3 py-2">{textoReceptor(t)}</td>
                <td className="px-3 py-2 whitespace-nowrap">
                  <span
                    title={t.motivo_revision ?? undefined}
                    className={t.estado === 'a_revisar' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}
                  >
                    {ESTADOS[t.estado] ?? t.estado}
                  </span>
                  {t.motivo_revision && <p className="mt-1 max-w-48 text-xs text-slate-500">{t.motivo_revision}</p>}
                </td>
                <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(t.capturado_en)}</td>
              </tr>
              {abierto === t.id && (
                <tr className="border-b bg-slate-50">
                  <td />
                  <td colSpan={COLUMNAS.length} className="space-y-3 px-3 py-3">
                    <EvidenciasReporte clientId={t.client_id} etiquetaFirma="Firma de quien recibe" />
                    <CorreccionReporte tabla="tanqueos" reporte={t} />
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
