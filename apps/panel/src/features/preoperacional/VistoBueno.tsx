import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { darVobo } from './consulta';
import { horaLocalAIso } from './formato';

/** Autoriza a operar una máquina Restringida. Queda quién lo dio y a qué hora. */
export function VistoBueno({ id }: { id: string }) {
  const cliente = useQueryClient();
  const [autorizado, setAutorizado] = useState('');
  const m = useMutation({
    mutationFn: () => darVobo(id, horaLocalAIso(autorizado)),
    onSuccess: () => {
      void cliente.invalidateQueries({ queryKey: ['reportes'] });
      void cliente.invalidateQueries({ queryKey: ['tablero-hoy'] });
    },
  });
  return (
    <section className="max-w-3xl rounded-md border border-amber-300 bg-amber-50 p-3">
      <div className="flex items-end gap-4">
        <div className="flex-1">
          <p className="font-medium">Máquina Restringida: espera su Vo.Bo. para operar</p>
          <label className="mt-2 block text-slate-600">
            Si autorizó por teléfono, a qué hora (opcional)
            <input
              type="datetime-local"
              value={autorizado}
              onChange={(e) => setAutorizado(e.target.value)}
              className="mt-1 block rounded-md border border-slate-300 bg-white px-2 py-1"
            />
          </label>
        </div>
        <button
          type="button"
          disabled={m.isPending}
          onClick={() => m.mutate()}
          className="w-40 shrink-0 rounded-md bg-indigo-600 px-3 py-1 text-sm text-white not-disabled:hover:bg-indigo-500 disabled:opacity-40"
        >
          {m.isPending ? 'Guardando…' : 'Dar Vo.Bo.'}
        </button>
      </div>
      {m.isError && <p role="alert" className="mt-2 text-right text-red-600">{m.error.message}</p>}
    </section>
  );
}
