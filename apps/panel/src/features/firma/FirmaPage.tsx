import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useRef, useState } from 'react';
import { useOutletContext } from 'react-router';
import { horaColombia } from '../reportes/formato';
import { guardarFirma, traerFirmaVigente } from './firma';
import { PadFirma, type PadFirmaHandle } from './PadFirma';

/**
 * La firma con la que la administradora da Vo.Bo. a preoperacionales.
 * El control diario lo firma la obra en el celular (HU-37). Guardar una nueva deja la anterior sin vigencia; lo ya
 * firmado conserva la firma con la que se firmó.
 */
export function FirmaPage() {
  const perfil = useOutletContext<{ id: string }>();
  const cliente = useQueryClient();
  const pad = useRef<PadFirmaHandle>(null);
  const [vacio, setVacio] = useState(true);
  const [mensaje, setMensaje] = useState<{ ok: boolean; texto: string } | null>(null);

  const vigente = useQuery({
    queryKey: ['firma', perfil.id],
    queryFn: () => traerFirmaVigente(perfil.id),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });

  const guardar = useMutation({
    mutationFn: async () => {
      const png = await pad.current?.aPng();
      if (!png) throw new Error('Firme en el recuadro antes de guardar.');
      await guardarFirma(png);
    },
    onSuccess: () => {
      setMensaje({ ok: true, texto: 'Firma guardada. Desde ahora se usa para el Vo.Bo. de los preoperacionales.' });
      pad.current?.borrar();
      void cliente.invalidateQueries({ queryKey: ['firma', perfil.id] });
    },
    onError: (e) => setMensaje({ ok: false, texto: e instanceof Error ? e.message : 'No se pudo guardar la firma.' }),
  });

  return (
    <main className="mx-auto max-w-2xl space-y-6 p-6">
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <h2 className="text-base font-semibold">Firma actual</h2>
        {vigente.isPending ? (
          <p className="mt-2 text-sm text-slate-500">Cargando…</p>
        ) : vigente.isError ? (
          <p className="mt-2 text-sm text-red-600">No se pudo cargar la firma. Revise la conexión.</p>
        ) : !vigente.data ? (
          <p className="mt-2 text-sm text-amber-800">
            Aún no tiene firma guardada. Sin ella no puede dar Vo.Bo. a los preoperacionales.
          </p>
        ) : (
          <div className="mt-3">
            {vigente.data.url ? (
              <img src={vigente.data.url} alt="Firma guardada" className="h-24 rounded border bg-white p-2" />
            ) : (
              <p className="text-sm text-slate-500">La imagen no está disponible en este momento.</p>
            )}
            <p className="mt-2 text-xs text-slate-500">Guardada el {horaColombia(vigente.data.creadaEn)}</p>
          </div>
        )}
      </section>

      <section className="rounded-lg bg-white p-5 shadow-sm">
        <h2 className="text-base font-semibold">{vigente.data ? 'Cambiar firma' : 'Guardar firma'}</h2>
        <p className="mt-1 text-sm text-slate-600">Firme con el mouse, un lápiz o el dedo.</p>
        <div className="mt-3">
          <PadFirma
            ref={pad}
            onCambio={(v) => {
              setVacio(v);
              setMensaje(null);
            }}
          />
        </div>
        <div className="mt-3 flex items-center gap-3">
          <button
            type="button"
            disabled={vacio || guardar.isPending}
            onClick={() => guardar.mutate()}
            className="rounded-md bg-indigo-700 not-disabled:hover:bg-indigo-500 px-4 py-2 text-white disabled:opacity-40"
          >
            {guardar.isPending ? 'Guardando…' : 'Guardar firma'}
          </button>
          <button
            type="button"
            disabled={vacio || guardar.isPending}
            onClick={() => pad.current?.borrar()}
            className="rounded-md px-3 py-2 text-slate-600 hover:bg-slate-100 disabled:opacity-40"
          >
            Borrar
          </button>
        </div>
        {mensaje && <p className={`mt-2 text-sm ${mensaje.ok ? 'text-emerald-700' : 'text-red-600'}`}>{mensaje.texto}</p>}
      </section>
    </main>
  );
}
