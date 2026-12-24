import { zodResolver } from '@hookform/resolvers/zod';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useState, type MouseEvent } from 'react';
import { useForm } from 'react-hook-form';
import { Link, useSearchParams } from 'react-router';
import { clicAbre } from '../marco/clic';
import { horaLocalAIso } from '../preoperacional/formato';
import { horaColombia } from '../reportes/formato';
import { cierreSchema, type Cierre } from './cierre';
import { FilaCampo } from './FilaCampo';
import { FotosNovedad } from './FotosNovedad';
import { HistorialNovedades } from './HistorialNovedades';
import { tituloNovedad } from './historial';
import {
  ESTADOS_EQUIPO,
  cerrarNovedad,
  liberarEquipo,
  porDecidir,
  textoAntiguedad,
  textoPlazo,
  textoReportadaPor,
  traerNovedadesAbiertas,
  type Novedad,
} from './novedades';

/** Las abiertas, para decidir, y el historial con todas (HU-41). */
export function NovedadesPage() {
  const [params] = useSearchParams();
  const historial = params.get('vista') === 'historial';
  const pestana = (activa: boolean) =>
    `border-b-2 px-3 py-2 ${activa ? 'border-indigo-600 font-semibold text-indigo-700' : 'border-transparent text-slate-600 hover:text-indigo-700'}`;
  return (
    <main className="p-6">
      <h2 className="mb-2 text-lg font-semibold">Novedades</h2>
      <nav className="mb-4 flex gap-2 border-b text-sm">
        <Link to="/novedades" aria-current={historial ? undefined : 'page'} className={pestana(!historial)}>Abiertas</Link>
        <Link to="/novedades?vista=historial" aria-current={historial ? 'page' : undefined} className={pestana(historial)}>Historial</Link>
      </nav>
      {historial ? <HistorialNovedades /> : <NovedadesAbiertas />}
    </main>
  );
}

/**
 * Novedades abiertas por equipo (HU-09): los No apto arriba. Cerrar una con
 * orden de trabajo y mecánico; al cerrar la última crítica, el equipo se libera.
 * En un No apto, "Liberar equipo" cierra todas sus críticas de una vez y el
 * celular del operador se desbloquea sin repetir el preoperacional. Las que
 * reporta la gente de campo esperan su decisión: bloquear, resolver o descartar.
 */
function NovedadesAbiertas() {
  const grupos = useQuery({ queryKey: ['novedades'], queryFn: traerNovedadesAbiertas, refetchInterval: 60_000 });
  const ahora = new Date();
  // Desde Hoy o una alerta se llega con ?ver=<id del equipo o de la novedad>: queda a la vista y resaltado.
  const [params] = useSearchParams();
  const ver = params.get('ver');
  useEffect(() => {
    if (ver && grupos.isSuccess) document.getElementById(`ver-${ver}`)?.scrollIntoView({ block: 'center' });
  }, [ver, grupos.isSuccess]);

  return (
    <>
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
              <section
                key={g.equipoId}
                id={`ver-${g.equipoId}`}
                className={`rounded-lg bg-white shadow-sm ${ver === g.equipoId ? 'ring-2 ring-indigo-500' : ''}`}
              >
                <header className="flex flex-wrap items-center gap-3 border-b px-4 py-2">
                  <span className="font-semibold">{g.codigo}</span>
                  <span className="text-sm text-slate-500">{g.tipo}</span>
                  <span className={`rounded px-2 py-0.5 text-xs font-semibold ${estado?.clase ?? ''}`}>
                    {estado?.etiqueta ?? g.estado}
                  </span>
                  {g.estado === 'no_apto' && <LiberarEquipo equipoId={g.equipoId} codigo={g.codigo} />}
                </header>
                <ul>
                  {g.novedades.map((n) => {
                    const Fila = porDecidir(n) ? FilaCampo : FilaNovedad;
                    return <Fila key={n.id} novedad={n} ahora={ahora} resaltada={n.id === ver} />;
                  })}
                </ul>
              </section>
            );
          })}
        </div>
      )}
    </>
  );
}

function FilaNovedad({ novedad: n, ahora, resaltada }: { novedad: Novedad; ahora: Date; resaltada: boolean }) {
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
      void cliente.invalidateQueries({ queryKey: ['novedades-historial'] });
      void cliente.invalidateQueries({ queryKey: ['alertas'] });
    },
  });
  const alClic = (e: MouseEvent) => {
    if (clicAbre(e.target as Element, window.getSelection()?.toString() ?? '', e.detail)) setCerrando(!cerrando);
  };
  const plazo = textoPlazo(n, ahora);
  const reporto = textoReportadaPor(n);
  const vencida = !n.critico && n.vence_en !== null && new Date(n.vence_en) < ahora;

  return (
    <li id={`ver-${n.id}`} className="border-b text-sm last:border-0">
      <div onClick={alClic} className={`fila-clic flex flex-wrap items-start gap-3 px-4 py-3 ${cerrando || resaltada ? 'fila-abierta' : ''}`}>
        <div className="min-w-64 flex-1">
          <p className="font-medium">
            {tituloNovedad(n)}
            {n.critico && <span className="ml-2 text-xs font-semibold text-red-700">{n.origen === 'campo' ? 'BLOQUEADO' : 'CRÍTICO'}</span>}
          </p>
          {n.item && n.descripcion && <p className="text-slate-700">{n.descripcion}</p>}
          {reporto && <p className="text-slate-700">{reporto}</p>}
          <p className="text-xs text-slate-500">
            Abierta {horaColombia(n.abierta_en)} · hace {textoAntiguedad(n.abierta_en, ahora)}
            {n.veces_reportada > 1 && ` · reportada ${n.veces_reportada} veces`}
          </p>
          {n.origen === 'campo' && n.client_id && <FotosNovedad clientId={n.client_id} />}
        </div>
        <span className={`whitespace-nowrap ${n.critico || vencida ? 'font-semibold text-red-700' : 'text-amber-800'}`}>{plazo}</span>
        {!cerrando && (
          <button type="button" onClick={() => setCerrando(true)} className="rounded-md border px-3 py-1 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50">
            Cerrar
          </button>
        )}
      </div>
      {cerrando && (
        <form onSubmit={handleSubmit((c) => cerrar.mutate(c))} className="flex flex-wrap items-end gap-3 bg-slate-50 px-4 py-3">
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
          <button type="submit" disabled={cerrar.isPending} className="rounded-md bg-indigo-700 not-disabled:hover:bg-indigo-500 px-4 py-1.5 text-white disabled:opacity-50">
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

/** Botón y formulario para liberar un equipo No apto (todas sus fallas críticas). */
function LiberarEquipo({ equipoId, codigo }: { equipoId: string; codigo: string }) {
  const cliente = useQueryClient();
  const [abierto, setAbierto] = useState(false);
  const { register, handleSubmit, formState, reset } = useForm<Cierre>({
    resolver: zodResolver(cierreSchema),
    defaultValues: { ordenTrabajo: '', mecanico: '', corregidaEn: '' },
  });
  const liberar = useMutation({
    mutationFn: (c: Cierre) => liberarEquipo(equipoId, c.ordenTrabajo, c.mecanico, horaLocalAIso(c.corregidaEn)),
    onSuccess: () => {
      setAbierto(false);
      reset();
      void cliente.invalidateQueries({ queryKey: ['novedades'] });
      void cliente.invalidateQueries({ queryKey: ['novedades-historial'] });
      void cliente.invalidateQueries({ queryKey: ['alertas'] });
      void cliente.invalidateQueries({ queryKey: ['tablero-hoy'] });
      void cliente.invalidateQueries({ queryKey: ['equipos'] });
    },
  });

  if (!abierto) {
    return (
      <button
        type="button"
        onClick={() => setAbierto(true)}
        className="ml-auto shrink-0 rounded-md bg-emerald-600 px-3 py-1 text-sm font-medium text-white hover:bg-emerald-700"
      >
        Liberar equipo
      </button>
    );
  }
  return (
    <form
      onSubmit={handleSubmit((c) => liberar.mutate(c))}
      className="ml-auto flex w-full flex-wrap items-end gap-3 rounded-md bg-slate-50 p-3 text-sm"
    >
      <p className="w-full text-slate-700">
        Cierra todas las fallas críticas de <strong>{codigo}</strong>. El operador puede seguir trabajando hoy sin hacer
        otro preoperacional (lo ve al abrir la app con señal).
      </p>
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
      <div className="flex shrink-0 gap-2">
        <button
          type="submit"
          disabled={liberar.isPending}
          className="w-36 rounded-md bg-emerald-600 px-4 py-1.5 text-white hover:bg-emerald-700 disabled:opacity-50"
        >
          {liberar.isPending ? 'Liberando…' : 'Liberar equipo'}
        </button>
        <button type="button" onClick={() => setAbierto(false)} className="px-2 py-1.5 text-slate-600">
          Cancelar
        </button>
      </div>
      {liberar.isError && <p className="w-full text-red-600">{liberar.error.message}</p>}
    </form>
  );
}
