import { useQuery } from '@tanstack/react-query';
import { traerEvidencias } from '../evidencias/evidencias';

/** Fotos de una novedad de campo. Llegan después del reporte. */
export function FotosNovedad({ clientId }: { clientId: string }) {
  const fotos = useQuery({
    queryKey: ['evidencias', clientId],
    queryFn: () => traerEvidencias([clientId]),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
    refetchInterval: 5 * 60_000,
  });
  if (fotos.isPending) return <p className="text-xs text-slate-500">Cargando fotos…</p>;
  if (fotos.isError) return <p className="text-xs text-red-600">No se pudieron cargar las fotos.</p>;
  const lista = fotos.data.filter((f) => f.categoria === 'foto' && f.url);
  if (lista.length === 0) return <p className="text-xs text-slate-500">Sin fotos.</p>;
  return (
    <div className="mt-1 flex flex-wrap gap-2">
      {lista.map((f) => (
        <a key={f.orden} href={f.url!} target="_blank" rel="noreferrer" title="Ver la foto completa">
          <img src={f.url!} alt={`Foto ${f.orden}`} className="h-16 w-16 rounded border object-cover" loading="lazy" />
        </a>
      ))}
    </div>
  );
}
