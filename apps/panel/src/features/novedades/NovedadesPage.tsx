import { zodResolver } from '@hookform/resolvers/zod';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { useForm } from 'react-hook-form';
import { horaLocalAIso } from '../preoperacional/formato';
import { horaColombia } from '../reportes/formato';
import { cierreSchema, type Cierre } from './cierre';
import {
  ESTADOS_EQUIPO,
  cerrarNovedad,
  textoAntiguedad,
  textoPlazo,
  textoReportadaPor,
  traerNovedadesAbiertas,
  type Novedad,
} from './novedades';

/**
 * Novedades abiertas por equipo (HU-09): los No apto arriba. Cerrar una con
 * orden de trabajo y mecánico; al cerrar la última crítica, el equipo se libera.
 */
export function NovedadesPage() {
  const grupos = useQuery({ queryKey: ['novedades'], queryFn: traerNovedadesAbiertas, refetchInterval: 60_000 });
  const ahora = new Date();

  return (
    <main className="p-6">
      <h2 className="mb-4 text-lg font-semibold">Novedades abiertas</h2>
      {grupos.isError ? (
        <p className="text-red-600">No se pudieron cargar las novedades. Revise la conexión.</p>
      ) : grupos.isPending ? (
        <p className="text-slate-500">Cargando…</p>
      ) : grupos.data.length === 0 ? (
        <p className="text-slate-500">No hay novedades abiertas.</p>
      ) : (
        <div className="space-y-4">
          {grupos.data.map((g) => {
            const estado = ESTADOS_EQUIPO[g.estado];
            return (
              <section key={g.equipoId} className="rounded-lg bg-white shadow-sm">
                <header className="flex items-center gap-3 border-b px-4 py-2">
                  <span className="font-semibold">{g.codigo}</span>
                  <span className="text-sm text-slate-500">{g.tipo}</span>
                  <span className={`rounded px-2 py-0.5 text-xs font-semibold ${estado?.clase ?? ''}`}>
                    {estado?.etiqueta ?? g.estado}
                  </span>
                </header>
                <ul>
                  {g.novedades.map((n) => (
                    <FilaNovedad key={n.id} novedad={n} ahora={ahora} />
                  ))}
                </ul>
              </section>
            );
          })}
        </div>
      )}
    </main>
  );
}

function FilaNovedad({ novedad: n, ahora }: { novedad: Novedad; ahora: Date }) {
  const cliente = useQueryClient();
  const [cerrando, setCerrando] = useState(false);
  const { register, handleSubmit, formState } = useForm<Cierre>({
    resolver: zodResolver(cierreSchema),
    defaultValues: { ordenTrabajo: '', mecanico: '', corregidaEn: '' },
  });
  const cerrar = useMutation({
    mutationFn: (c: Cierre) => cerrarNovedad(n.id, c.ordenTrabajo, c.mecanico, horaLocalAIso(c.corregidaEn)),
    onSuccess: () => {
      void cliente.invalidateQueries({ queryKey: ['novedades'] });
      void cliente.invalidateQueries({ queryKey: ['alertas'] });
    },
  });
  const plazo = textoPlazo(n, ahora);
  const reporto = textoReportadaPor(n);
  const vencida = !n.critico && n.vence_en !== null && new Date(n.vence_en) < ahora;

  return (
    <li className="border-b px-4 py-3 text-sm last:border-0">
      <div className="flex flex-wrap items-start gap-3">
        <div className="min-w-64 flex-1">
          <p className="font-medium">
            {n.item?.numero}. {n.item?.texto}
            {n.critico && <span className="ml-2 text-xs font-semibold text-red-700">CRÍTICO</span>}
          </p>
          {n.descripcion && <p className="text-slate-700">{n.descripcion}</p>}
          {reporto && <p className="text-slate-700">{reporto}</p>}
          <p className="text-xs text-slate-500">
            Abierta {horaColombia(n.abierta_en)} · hace {textoAntiguedad(n.abierta_en, ahora)}
            {n.veces_reportada > 1 && ` · reportada ${n.veces_reportada} veces`}
          </p>
        </div>
        <span className={`whitespace-nowrap ${n.critico || vencida ? 'font-semibold text-red-700' : 'text-amber-800'}`}>{plazo}</span>
        {!cerrando && (
          <button type="button" onClick={() => setCerrando(true)} className="rounded-md border px-3 py-1 hover:bg-slate-50">
            Cerrar
          </button>
        )}
      </div>
      {cerrando && (
        <form onSubmit={handleSubmit((c) => cerrar.mutate(c))} className="mt-3 flex flex-wrap items-end gap-3 rounded-md bg-slate-50 p-3">
          <label className="flex flex-col">
            Orden de trabajo
            <input {...register('ordenTrabajo')} className="mt-1 rounded-md border px-2 py-1" />
            {formState.errors.ordenTrabajo && <span className="text-xs text-red-600">{formState.errors.ordenTrabajo.message}</span>}
          </label>
          <label className="flex flex-col">
            Mecánico
            <input {...register('mecanico')} className="mt-1 rounded-md border px-2 py-1" />
            {formState.errors.mecanico && <span className="text-xs text-red-600">{formState.errors.mecanico.message}</span>}
          </label>
          <label className="flex flex-col">
            Corregida (opcional)
            <input type="datetime-local" {...register('corregidaEn')} className="mt-1 rounded-md border px-2 py-1" />
          </label>
          <button type="submit" disabled={cerrar.isPending} className="rounded-md bg-indigo-700 px-4 py-1.5 text-white hover:bg-indigo-600 disabled:opacity-50">
            {cerrar.isPending ? 'Guardando…' : 'Cerrar novedad'}
          </button>
          <button type="button" onClick={() => setCerrando(false)} className="px-2 py-1.5 text-slate-600">
            Cancelar
          </button>
          {cerrar.isError && <p className="w-full text-red-600">{cerrar.error.message}</p>}
        </form>
      )}
    </li>
  );
}
