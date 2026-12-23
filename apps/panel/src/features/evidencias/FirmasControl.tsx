import { useQuery } from '@tanstack/react-query';
import type { ReporteDiarioFila } from '../reportes/consulta';
import { horaColombia } from '../reportes/formato';
import { firmaDe, traerEvidencias } from './evidencias';

/**
 * Las dos firmas del control diario (HU-37): la del operario y la del
 * representante de la obra. La imagen llega después del reporte.
 */
export function FirmasControl({ reporte: r }: { reporte: ReporteDiarioFila }) {
  const evidencias = useQuery({
    queryKey: ['evidencias', r.client_id],
    queryFn: () => traerEvidencias([r.client_id]),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });
  const lista = evidencias.data ?? [];
  const falta = evidencias.isPending ? 'Cargando…' : r.hecho_por ? 'Sin firma: el control se hizo en el panel' : 'Sin firma o aún no llega del celular';

  return (
    <div className="flex flex-wrap gap-x-10 gap-y-3 text-sm">
      <Firma titulo="Operario" quien={r.operador?.nombre ?? ''} url={firmaDe(lista, 'operario')} falta={falta} />
      <Firma
        titulo="Representante de la obra"
        quien={
          r.representante_firmado_en
            ? [r.representante_nombre, r.representante_cedula && `C.C. ${r.representante_cedula}`, horaColombia(r.representante_firmado_en)]
                .filter(Boolean)
                .join(' · ')
            : ''
        }
        url={firmaDe(lista, 'representante')}
        falta={r.representante_firmado_en ? (evidencias.isPending ? 'Cargando…' : 'La imagen aún no llega del celular') : 'Sin firma'}
      />
      {r.firmado_en && (
        <p className="w-full text-xs text-slate-500">
          Firma anterior de la administradora ({horaColombia(r.firmado_en)}): queda solo como historial.
        </p>
      )}
      {evidencias.isError && <p className="w-full text-red-600">No se pudieron cargar las firmas.</p>}
    </div>
  );
}

function Firma({ titulo, quien, url, falta }: { titulo: string; quien: string; url: string | null; falta: string }) {
  return (
    <div>
      <p className="text-slate-600">{titulo}</p>
      {url ? (
        <img src={url} alt={`Firma: ${titulo}`} className="my-1 h-16 rounded border bg-white px-2" />
      ) : (
        <p className="my-1 text-slate-500">{falta}</p>
      )}
      {quien && <p className="text-xs text-slate-600">{quien}</p>}
    </div>
  );
}
