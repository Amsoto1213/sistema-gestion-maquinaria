import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { horaColombia } from '../reportes/formato';
import { FotosNovedad } from './FotosNovedad';
import {
  TIPOS_CAMPO,
  bloquearPorNovedad,
  resolverNovedad,
  textoAntiguedad,
  textoReportadaPor,
  type CierreCampo,
  type Novedad,
} from './novedades';

type Accion = 'bloquear' | CierreCampo;

const ACCIONES: Record<Accion, { boton: string; explica: string; nota?: string; confirmar: string; clase: string }> = {
  bloquear: {
    boton: 'Bloquear equipo',
    explica:
      'El equipo queda No apto hasta que lo libere con orden de trabajo y mecánico. El operador ve el aviso en su celular cuando tenga señal.',
    confirmar: 'Bloquear equipo',
    clase: 'bg-red-600 not-disabled:hover:bg-red-700',
  },
  resuelta: {
    boton: 'Resuelta',
    explica: 'El equipo sigue trabajando. Queda en el historial.',
    nota: '¿Qué se hizo?',
    confirmar: 'Guardar',
    clase: 'bg-indigo-600 not-disabled:hover:bg-indigo-500',
  },
  descartada: {
    boton: 'Descartar',
    explica: 'Sale de esta lista. Queda en el historial con el motivo.',
    nota: '¿Por qué se descarta?',
    confirmar: 'Descartar',
    clase: 'bg-indigo-600 not-disabled:hover:bg-indigo-500',
  },
};

/** Una novedad que reportó la persona de campo y espera la decisión de la administradora (HU-41). */
export function FilaCampo({ novedad: n, ahora, resaltada }: { novedad: Novedad; ahora: Date; resaltada: boolean }) {
  const cliente = useQueryClient();
  const [accion, setAccion] = useState<Accion | null>(null);
  const [nota, setNota] = useState('');
  const m = useMutation({
    mutationFn: (a: Accion) => (a === 'bloquear' ? bloquearPorNovedad(n.id) : resolverNovedad(n.id, a, nota)),
    onSuccess: () => {
      for (const clave of ['novedades', 'novedades-historial', 'novedades-equipo', 'alertas', 'tablero-hoy', 'equipos']) {
        void cliente.invalidateQueries({ queryKey: [clave] });
      }
    },
  });
  const abrir = (a: Accion) => (m.reset(), setNota(''), setAccion(a));
  const a = accion && ACCIONES[accion];

  return (
    <li id={`ver-${n.id}`} className="border-b text-sm last:border-0">
      <div className={`flex flex-wrap items-start gap-3 px-4 py-3 ${accion || resaltada ? 'fila-abierta' : ''}`}>
        <div className="min-w-64 flex-1">
          <p className="font-medium">
            <span className="mr-2 rounded bg-amber-100 px-2 py-0.5 text-xs font-semibold text-amber-900">{TIPOS_CAMPO[n.tipo ?? ''] ?? 'Campo'}</span>
            {n.descripcion}
          </p>
          <p className="text-slate-700">{[textoReportadaPor(n), n.obra?.nombre].filter(Boolean).join(' · ')}</p>
          <p className="text-xs text-slate-500">
            {horaColombia(n.abierta_en)} · hace {textoAntiguedad(n.abierta_en, ahora)}
          </p>
          {n.client_id && <FotosNovedad clientId={n.client_id} />}
        </div>
        <div className="flex shrink-0 gap-2">
          {(Object.keys(ACCIONES) as Accion[]).map((x) => (
            <button
              key={x}
              type="button"
              aria-pressed={accion === x}
              disabled={m.isPending}
              onClick={() => abrir(x)}
              className={`rounded-md border px-3 py-1 disabled:opacity-50 ${
                x === 'bloquear'
                  ? 'border-red-600 text-red-700 not-disabled:hover:bg-red-50'
                  : 'not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50'
              }`}
            >
              {ACCIONES[x].boton}
            </button>
          ))}
        </div>
      </div>
      {accion && a && (
        <form
          onSubmit={(e) => {
            e.preventDefault();
            if (!m.isPending && (!a.nota || nota.trim())) m.mutate(accion);
          }}
          className="flex flex-wrap items-end gap-3 bg-slate-50 px-4 py-3"
        >
          <p className="w-full text-slate-700">{a.explica}</p>
          {a.nota && (
            <label className="flex min-w-64 flex-1 flex-col">
              {a.nota}
              <input autoFocus maxLength={1000} value={nota} onChange={(e) => setNota(e.target.value)} className="mt-1 rounded-md border bg-white px-2 py-1" />
            </label>
          )}
          <div className="ml-auto flex shrink-0 gap-2">
            <button type="button" onClick={() => setAccion(null)} className="px-2 py-1.5 text-slate-600">
              Cancelar
            </button>
            <button
              type="submit"
              disabled={m.isPending || (!!a.nota && !nota.trim())}
              className={`w-40 rounded-md px-4 py-1.5 text-white disabled:opacity-50 ${a.clase}`}
            >
              {m.isPending ? 'Guardando…' : a.confirmar}
            </button>
          </div>
          {m.isError && <p className="w-full text-right text-red-600">{m.error.message}</p>}
        </form>
      )}
    </li>
  );
}
