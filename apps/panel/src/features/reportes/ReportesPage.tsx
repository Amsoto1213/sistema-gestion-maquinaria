import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { useForm, useWatch } from 'react-hook-form';
import { useOutletContext, useSearchParams } from 'react-router';
import { supabase } from '../../lib/supabase';
import { AvisosEnvio } from '../avisos/AvisosEnvio';
import { traerPaginaPreop, traerTodoPreop, type PreoperacionalFila } from '../preoperacional/consulta';
import { descargarExcelPreop } from '../preoperacional/excel';
import { TablaPreoperacional } from '../preoperacional/TablaPreoperacional';
import { POR_PAGINA, traerCatalogos, traerPagina, traerTodo, type Opcion, type ReporteDiarioFila } from './consulta';
import { descargarExcel } from './excel';
import { TIPOS_REPORTE, filtrosAUrl, filtrosDesdeUrl, type Filtros } from './filtros';
import { ESTADOS, fechaCorta, horaColombia, textoNovedades } from './formato';

type FormFiltros = Pick<Filtros, 'tipo'> & Record<'obra' | 'equipo' | 'persona' | 'desde' | 'hasta' | 'vobo', string>;

function aFormulario(f: Filtros): FormFiltros {
  return {
    tipo: f.tipo,
    obra: f.obra ?? '',
    equipo: f.equipo ?? '',
    persona: f.persona ?? '',
    desde: f.desde ?? '',
    hasta: f.hasta ?? '',
    vobo: f.vobo ?? '',
  };
}

const lectura = (v: number | null) => (v === null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));

export function ReportesPage() {
  const perfil = useOutletContext<{ nombre: string }>();
  const [params, setParams] = useSearchParams();
  const filtros = filtrosDesdeUrl(params);
  const [errorExportar, setErrorExportar] = useState<string | null>(null);
  const [exportando, setExportando] = useState(false);

  const catalogos = useQuery({ queryKey: ['catalogos'], queryFn: traerCatalogos, staleTime: 5 * 60_000 });
  const esPreop = filtros.tipo === 'preoperacional';
  const pagina = useQuery<{ filas: ReporteDiarioFila[] | PreoperacionalFila[]; total: number }>({
    queryKey: ['reportes', filtros],
    queryFn: () => (esPreop ? traerPaginaPreop(filtros) : traerPagina(filtros)),
    placeholderData: keepPreviousData,
  });

  const { register, handleSubmit, reset, control } = useForm<FormFiltros>({ defaultValues: aFormulario(filtros) });
  const tipoElegido = useWatch({ control, name: 'tipo' });
  const claveUrl = params.toString();
  // Si la URL cambia (atrás/adelante del navegador), el formulario la sigue.
  useEffect(() => reset(aFormulario(filtrosDesdeUrl(new URLSearchParams(claveUrl)))), [claveUrl, reset]);

  const aplicar = handleSubmit((form) =>
    setParams(
      filtrosAUrl({
        ...form,
        // El filtro de Vo.Bo. solo existe para el preoperacional.
        vobo: form.tipo === 'preoperacional' && (form.vobo === 'pendiente' || form.vobo === 'dado') ? form.vobo : undefined,
        pagina: 1,
      }),
    ),
  );
  const irAPagina = (n: number) => setParams(filtrosAUrl({ ...filtros, pagina: n }));

  async function exportar() {
    setErrorExportar(null);
    setExportando(true);
    try {
      const hoy = new Date().toLocaleDateString('en-CA', { timeZone: 'America/Bogota' });
      if (esPreop) {
        await descargarExcelPreop(await traerTodoPreop(filtros), `preoperacional_${hoy}.xlsx`);
      } else {
        await descargarExcel(await traerTodo(filtros), `control-diario_${hoy}.xlsx`);
      }
    } catch (e) {
      setErrorExportar(e instanceof Error ? e.message : 'No se pudo exportar.');
    } finally {
      setExportando(false);
    }
  }

  const total = pagina.data?.total ?? 0;
  const paginas = Math.max(1, Math.ceil(total / POR_PAGINA));

  return (
    <div className="min-h-screen bg-slate-50">
      <header className="flex items-center justify-between border-b bg-white px-6 py-3">
        <h1 className="text-lg font-semibold">H&amp;N Maquinaria · Reportes</h1>
        <div className="flex items-center gap-4 text-sm">
          <span className="text-slate-600">{perfil.nombre}</span>
          <button type="button" onClick={() => supabase.auth.signOut()} className="text-indigo-700 hover:underline">
            Salir
          </button>
        </div>
      </header>

      <main className="p-6">
        <AvisosEnvio />
        <form onSubmit={aplicar} className="flex flex-wrap items-end gap-3 rounded-lg bg-white p-4 shadow-sm">
          <Campo etiqueta="Tipo">
            <select {...register('tipo')} className={entrada}>
              {Object.entries(TIPOS_REPORTE).map(([valor, t]) => (
                <option key={valor} value={valor}>{t.etiqueta}</option>
              ))}
            </select>
          </Campo>
          <Selector etiqueta="Obra" opciones={catalogos.data?.obras} {...register('obra')} />
          <Selector etiqueta="Equipo" opciones={catalogos.data?.equipos} {...register('equipo')} />
          <Selector etiqueta="Persona" opciones={catalogos.data?.personas} {...register('persona')} />
          {tipoElegido === 'preoperacional' && (
            <Campo etiqueta="Vo.Bo.">
              <select {...register('vobo')} className={entrada}>
                <option value="">Todos</option>
                <option value="pendiente">Pendientes</option>
                <option value="dado">Con Vo.Bo.</option>
              </select>
            </Campo>
          )}
          <Campo etiqueta="Desde">
            <input type="date" {...register('desde')} className={entrada} />
          </Campo>
          <Campo etiqueta="Hasta">
            <input type="date" {...register('hasta')} className={entrada} />
          </Campo>
          <button type="submit" className="rounded-md bg-indigo-700 px-4 py-2 text-white hover:bg-indigo-600">
            Filtrar
          </button>
          <button
            type="button"
            onClick={() => setParams(new URLSearchParams())}
            className="rounded-md px-3 py-2 text-slate-600 hover:bg-slate-100"
          >
            Limpiar
          </button>
          <div className="ml-auto flex flex-col items-end">
            <button
              type="button"
              onClick={exportar}
              disabled={exportando || total === 0}
              className="rounded-md border border-emerald-700 px-4 py-2 text-emerald-800 hover:bg-emerald-50 disabled:opacity-50"
            >
              {exportando ? 'Exportando…' : 'Exportar a Excel'}
            </button>
            {errorExportar && <p className="mt-1 max-w-xs text-sm text-red-600">{errorExportar}</p>}
          </div>
        </form>

        {catalogos.isError && <p className="mt-3 text-sm text-red-600">No se pudieron cargar las listas de los filtros.</p>}

        <section className="mt-4 overflow-x-auto rounded-lg bg-white shadow-sm">
          {pagina.isError ? (
            <p className="p-6 text-red-600">No se pudieron cargar los reportes. Revise la conexión.</p>
          ) : pagina.isPending ? (
            <p className="p-6 text-slate-500">Cargando…</p>
          ) : total === 0 ? (
            <p className="p-6 text-slate-500">No hay reportes con estos filtros.</p>
          ) : esPreop ? (
            <TablaPreoperacional
              filas={pagina.data.filas as PreoperacionalFila[]}
              atenuada={pagina.isPlaceholderData}
            />
          ) : (
            <table className="w-full text-left text-sm">
              <thead className="border-b bg-slate-50 text-slate-600">
                <tr>
                  {['Fecha', 'Obra', 'Equipo', 'Operador', 'Inicial', 'Final', 'Trabajado', 'Standby', 'Novedades', 'Observaciones', 'Estado', 'Firma', 'Recibido'].map((t) => (
                    <th key={t} className="px-3 py-2 font-medium whitespace-nowrap">{t}</th>
                  ))}
                </tr>
              </thead>
              <tbody className={pagina.isPlaceholderData ? 'opacity-50' : ''}>
                {(pagina.data.filas as ReporteDiarioFila[]).map((r) => (
                  <tr key={r.id} className="border-b last:border-0 hover:bg-slate-50">
                    <td className="px-3 py-2 whitespace-nowrap">{fechaCorta(r.fecha)}</td>
                    <td className="px-3 py-2">{r.obra?.nombre ?? '—'}</td>
                    <td className="px-3 py-2 whitespace-nowrap" title={r.equipo?.tipo}>{r.equipo?.codigo}</td>
                    <td className="px-3 py-2">{r.operador?.nombre}</td>
                    <td className="px-3 py-2 text-right">{lectura(r.lectura_inicial)}</td>
                    <td className="px-3 py-2 text-right">{lectura(r.lectura_final)}</td>
                    <td className="px-3 py-2 text-right">
                      {lectura(r.trabajado)} {r.trabajado !== null && r.equipo?.unidad}
                    </td>
                    <td className="px-3 py-2">{r.hubo_standby ? 'Sí' : 'No'}</td>
                    <td className="px-3 py-2">{textoNovedades(r.novedades, r.novedad_otro) || '—'}</td>
                    {/* Una línea para no estirar la fila; el texto completo al pasar el mouse y en el Excel. */}
                    <td className="max-w-56 truncate px-3 py-2" title={r.observaciones ?? undefined}>
                      {r.observaciones || '—'}
                    </td>
                    <td className="px-3 py-2 whitespace-nowrap">
                      <span
                        title={r.motivo_revision ?? undefined}
                        className={r.estado === 'a_revisar' ? 'rounded bg-amber-100 px-2 py-0.5 text-amber-900' : ''}
                      >
                        {ESTADOS[r.estado] ?? r.estado}
                      </span>
                      {r.motivo_revision && <p className="mt-1 max-w-48 text-xs text-slate-500">{r.motivo_revision}</p>}
                    </td>
                    <td className="px-3 py-2 whitespace-nowrap">{r.firmado_en ? 'Firmado' : 'Pendiente'}</td>
                    <td className="px-3 py-2 whitespace-nowrap text-slate-500">{horaColombia(r.recibido_en)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>

        {total > 0 && (
          <nav className="mt-3 flex items-center justify-between text-sm text-slate-600">
            <span>{total} {esPreop ? 'preoperacionales' : 'reportes'}</span>
            <div className="flex items-center gap-2">
              <button type="button" disabled={filtros.pagina <= 1} onClick={() => irAPagina(filtros.pagina - 1)} className={paso}>
                Anterior
              </button>
              <span>Página {filtros.pagina} de {paginas}</span>
              <button type="button" disabled={filtros.pagina >= paginas} onClick={() => irAPagina(filtros.pagina + 1)} className={paso}>
                Siguiente
              </button>
            </div>
          </nav>
        )}
      </main>
    </div>
  );
}

const entrada = 'mt-1 rounded-md border border-slate-300 bg-white px-2 py-1.5';
const paso = 'rounded-md border px-3 py-1 disabled:opacity-40';

function Campo({ etiqueta, children }: { etiqueta: string; children: React.ReactNode }) {
  return (
    <label className="flex flex-col text-sm font-medium text-slate-700">
      {etiqueta}
      {children}
    </label>
  );
}

function Selector({
  etiqueta,
  opciones,
  ...select
}: { etiqueta: string; opciones: Opcion[] | undefined } & React.ComponentProps<'select'>) {
  return (
    <Campo etiqueta={etiqueta}>
      <select {...select} className={`${entrada} min-w-40`}>
        <option value="">Todas</option>
        {opciones?.map((o) => (
          <option key={o.id} value={o.id}>{o.etiqueta}</option>
        ))}
      </select>
    </Campo>
  );
}
