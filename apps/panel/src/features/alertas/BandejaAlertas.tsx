import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import { horaColombia } from '../reportes/formato';
import { TIPOS_ALERTA, escucharAlertas, marcarVistas, traerAlertasSinVer } from './alertas';

/**
 * Contador y bandeja de alertas en el encabezado (HU-09). Se actualiza en
 * tiempo real; si Realtime falla, igual se refresca cada minuto.
 */
export function BandejaAlertas({ perfilId }: { perfilId: string }) {
  const cliente = useQueryClient();
  const [abierta, setAbierta] = useState(false);
  const alertas = useQuery({ queryKey: ['alertas'], queryFn: traerAlertasSinVer, refetchInterval: 60_000 });

  useEffect(
    () =>
      escucharAlertas(() => {
        void cliente.invalidateQueries({ queryKey: ['alertas'] });
        // Una alerta nueva viene con un preoperacional y novedades nuevas.
        void cliente.invalidateQueries({ queryKey: ['reportes'] });
        void cliente.invalidateQueries({ queryKey: ['novedades'] });
      }),
    [cliente],
  );

  const vistas = useMutation({
    mutationFn: (ids: number[]) => marcarVistas(ids, perfilId),
    onSuccess: () => void cliente.invalidateQueries({ queryKey: ['alertas'] }),
  });

  const lista = alertas.data ?? [];
  const n = lista.length;
  const hayNoApto = lista.some((a) => a.tipo === 'no_apto');

  return (
    <div className="relative">
      <button
        type="button"
        onClick={() => setAbierta((v) => !v)}
        className={`rounded-md px-3 py-1 ${n > 0 ? (hayNoApto ? 'bg-red-600 text-white' : 'bg-amber-500 text-white') : 'text-slate-600 hover:bg-slate-100'}`}
        aria-label={`Alertas: ${n} sin ver`}
      >
        Alertas{n > 0 && ` (${n})`}
      </button>
      {abierta && (
        <div className="absolute right-0 z-10 mt-2 w-[28rem] max-w-[90vw] rounded-lg border bg-white p-3 text-sm shadow-lg">
          {alertas.isError && <p className="text-red-600">No se pudieron cargar las alertas.</p>}
          {n === 0 ? (
            <p className="text-slate-500">No hay alertas sin ver.</p>
          ) : (
            <>
              <ul className="max-h-96 space-y-2 overflow-y-auto">
                {lista.map((a) => {
                  const tipo = TIPOS_ALERTA[a.tipo];
                  return (
                    <li key={a.id} className="flex items-start gap-2 border-b pb-2 last:border-0">
                      <span className={`rounded px-2 py-0.5 text-xs font-semibold whitespace-nowrap ${tipo?.clase ?? ''}`}>
                        {tipo?.etiqueta ?? a.tipo}
                      </span>
                      <div className="flex-1">
                        <p className="font-medium">{a.equipo?.codigo}</p>
                        <p className="text-slate-700">{a.mensaje}</p>
                        <p className="text-xs text-slate-500">{horaColombia(a.creada_en)}</p>
                      </div>
                      <button
                        type="button"
                        onClick={() => vistas.mutate([a.id])}
                        className="text-xs text-indigo-700 hover:underline"
                      >
                        Vista
                      </button>
                    </li>
                  );
                })}
              </ul>
              <div className="mt-3 flex items-center justify-between">
                <Link to="/novedades" onClick={() => setAbierta(false)} className="text-indigo-700 hover:underline">
                  Ver novedades
                </Link>
                <button
                  type="button"
                  disabled={vistas.isPending}
                  onClick={() => vistas.mutate(lista.map((a) => a.id))}
                  className="rounded-md border px-3 py-1 hover:bg-slate-50 disabled:opacity-50"
                >
                  Marcar todas como vistas
                </button>
              </div>
              {vistas.isError && <p className="mt-2 text-red-600">{vistas.error.message}</p>}
            </>
          )}
        </div>
      )}
    </div>
  );
}
