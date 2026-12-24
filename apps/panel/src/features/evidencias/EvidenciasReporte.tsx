import { useQuery } from '@tanstack/react-query';
import { firmaDe, traerEvidencias } from './evidencias';

/**
 * Firmas y fotos de un tanqueo o un viaje: la de quien recibe (S4) y la del
 * conductor o el encargado que lo reporta (HU-38). Llegan después
 * del reporte: mientras no estén, se dice que vienen en camino.
 */
export function EvidenciasReporte({ clientId, quienReporta, enPanel = false }: { clientId: string; quienReporta: string; /** Lo creó la administradora: no hay celular que mande nada. */ enPanel?: boolean }) {
  const evidencias = useQuery({
    queryKey: ['evidencias', clientId],
    queryFn: () => traerEvidencias([clientId]),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });
  const lista = evidencias.data ?? [];
  const firmas = [
    ['Firma de quien recibe', firmaDe(lista, 'recibe')],
    [quienReporta, firmaDe(lista, 'reporta')],
  ] as const;
  const fotos = lista.filter((e) => e.categoria === 'foto' && e.url);

  return (
    <div className="flex flex-wrap items-center gap-4 text-sm">
      {firmas.map(([etiqueta, url]) => (
        <div key={etiqueta} className="flex items-center gap-2">
          <span className="text-slate-600">{etiqueta}:</span>
          {url ? (
            <img src={url} alt={etiqueta} className="h-12 rounded border bg-white px-2" />
          ) : (
            <span className="text-slate-500">{evidencias.isPending ? 'Cargando…' : enPanel ? 'Sin firma: se hizo en el panel' : 'Sin firma o aún no llega del celular'}</span>
          )}
        </div>
      ))}
      <div className="flex items-center gap-2">
        <span className="text-slate-600">Fotos:</span>
        {fotos.length === 0 && <span className="text-slate-500">{evidencias.isPending ? 'Cargando…' : 'Ninguna'}</span>}
        {fotos.map((f, i) => (
          <a key={i} href={f.url!} target="_blank" rel="noreferrer" title="Ver la foto completa">
            <img src={f.url!} alt={`Foto ${i + 1}`} className="h-16 w-16 rounded border object-cover" loading="lazy" />
          </a>
        ))}
      </div>
      {evidencias.isError && <p className="w-full text-red-600">No se pudieron cargar las fotos.</p>}
    </div>
  );
}
