import { useQuery } from '@tanstack/react-query';
import { traerEvidencias } from './evidencias';

/**
 * Firma de quien recibe y fotos de un tanqueo o un viaje (S4). Llegan después
 * del reporte: mientras no estén, se dice que vienen en camino.
 */
export function EvidenciasReporte({ clientId, etiquetaFirma }: { clientId: string; etiquetaFirma: string }) {
  const evidencias = useQuery({
    queryKey: ['evidencias', clientId],
    queryFn: () => traerEvidencias([clientId]),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });
  const lista = evidencias.data ?? [];
  const firma = lista.find((e) => e.categoria === 'firma');
  const fotos = lista.filter((e) => e.categoria === 'foto' && e.url);

  return (
    <div className="flex flex-wrap items-center gap-4 text-sm">
      <div className="flex items-center gap-2">
        <span className="text-slate-600">{etiquetaFirma}:</span>
        {firma?.url ? (
          <img src={firma.url} alt={etiquetaFirma} className="h-12 rounded border bg-white px-2" />
        ) : (
          <span className="text-slate-500">{evidencias.isPending ? 'Cargando…' : 'Sin firma o aún no llega del celular'}</span>
        )}
      </div>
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
