import { useQuery } from '@tanstack/react-query';
import type { ItemMalo } from '../preoperacional/formato';
import { indexarEvidencias, traerEvidencias } from './evidencias';

/**
 * Ítems en M con su foto, y la firma del operador (HU-19/HU-27). Las fotos
 * llegan después del reporte: mientras no estén, se dice que vienen en camino.
 */
export function DetalleEvidencias({ reporteClientId, malos }: { reporteClientId: string; malos: ItemMalo[] }) {
  const ids = [reporteClientId, ...malos.map((m) => m.clientId).filter((id): id is string => !!id)];
  const evidencias = useQuery({
    queryKey: ['evidencias', reporteClientId],
    queryFn: () => traerEvidencias(ids),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });
  const indice = indexarEvidencias(evidencias.data ?? []);
  const firma = indice.get(`${reporteClientId}:firma`);

  return (
    <div className="space-y-3">
      {malos.length === 0 && <p className="text-sm text-emerald-700">Todos los ítems salieron bien.</p>}
      <ul className="space-y-2">
        {malos.map((m) => {
          const foto = m.clientId ? indice.get(`${m.clientId}:foto`) : undefined;
          return (
            <li key={m.numero} className="flex items-start gap-3">
              <Miniatura url={foto?.url} etiqueta={`Foto del ítem ${m.numero}`} cargando={evidencias.isPending} />
              <div>
                <span className="font-medium">{m.numero}. {m.texto}</span>
                {m.critico && <span className="ml-2 text-xs font-semibold text-red-700">CRÍTICO</span>}
                {m.observacion && <p className="text-slate-600">{m.observacion}</p>}
              </div>
            </li>
          );
        })}
      </ul>
      <div className="flex items-center gap-3 text-sm">
        <span className="text-slate-600">Firma del operador:</span>
        {firma?.url ? (
          <img src={firma.url} alt="Firma del operador" className="h-12 rounded border bg-white px-2" />
        ) : (
          <span className="text-slate-500">{evidencias.isPending ? 'Cargando…' : 'Aún no llega del celular'}</span>
        )}
      </div>
      {evidencias.isError && <p className="text-sm text-red-600">No se pudieron cargar las fotos.</p>}
    </div>
  );
}

function Miniatura({ url, etiqueta, cargando }: { url: string | null | undefined; etiqueta: string; cargando: boolean }) {
  if (!url) {
    return (
      <div className="flex h-16 w-16 shrink-0 items-center justify-center rounded border border-dashed text-center text-[10px] leading-tight text-slate-400">
        {cargando ? '…' : 'Sin foto aún'}
      </div>
    );
  }
  return (
    <a href={url} target="_blank" rel="noreferrer" title="Ver la foto completa" className="shrink-0">
      <img src={url} alt={etiqueta} className="h-16 w-16 rounded border object-cover" loading="lazy" />
    </a>
  );
}
