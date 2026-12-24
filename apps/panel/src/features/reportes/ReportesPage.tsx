import { useQuery } from '@tanstack/react-query';
import { useEffect, useRef, useState } from 'react';
import { useForm, useWatch } from 'react-hook-form';
import { useSearchParams } from 'react-router';
import { Lista } from '../marco/Lista';
import { traerCampos } from '../formularios/formularios';
import { AvisosEnvio } from '../avisos/AvisosEnvio';
import { traerPaginaPreop, traerTodoPreop, type PreoperacionalFila } from '../preoperacional/consulta';
import { descargarExcelPreop } from '../preoperacional/excel';
import { TablaPreoperacional } from '../preoperacional/TablaPreoperacional';
import { POR_PAGINA, traerCatalogos, traerPagina, traerTodo, type Opcion, type ReporteDiarioFila } from './consulta';
import { descargarExcel } from './excel';
import { TablaControlDiario } from './TablaControlDiario';
import { traerPaginaViajes, traerTodoViajes, type ViajeFila } from '../viajes/consulta';
import { descargarExcelViajes } from '../viajes/excel';
import { TablaViajes } from '../viajes/TablaViajes';
import { ControlesFaltantes } from '../faltantes/ControlesFaltantes';
import { CrearReporte } from '../crear/CrearReporte';
import { PedidosCorreccion } from '../pedidos/PedidosCorreccion';
import { PedidosCombustible } from '../tanqueos/PedidosCombustible';
import { traerPaginaTanqueos, traerTodoTanqueos, type TanqueoFila } from '../tanqueos/consulta';
import { descargarExcelTanqueos } from '../tanqueos/excel';
import { TablaTanqueos } from '../tanqueos/TablaTanqueos';
import { TIPOS_REPORTE, cambiaronFiltros, filtrosAUrl, filtrosDesdeUrl, mismoTipo, urlDelFormulario, type Filtros } from './filtros';
import { mensajeClaro } from '../../lib/errores';

/** Espera tras el último cambio antes de filtrar (las fechas se escriben por partes). */
const ESPERA_FILTRO_MS = 400;

type FormFiltros = Pick<Filtros, 'tipo'> & Record<'obra' | 'equipo' | 'persona' | 'desde' | 'hasta' | 'vobo' | 'pago', string>;

function aFormulario(f: Filtros): FormFiltros {
  return {
    tipo: f.tipo,
    obra: f.obra ?? '',
    equipo: f.equipo ?? '',
    persona: f.persona ?? '',
    desde: f.desde ?? '',
    hasta: f.hasta ?? '',
    vobo: f.vobo ?? '',
    pago: f.pago ?? '',
  };
}

export function ReportesPage() {
  const [params, setParams] = useSearchParams();
  const filtros = filtrosDesdeUrl(params);
  const [errorExportar, setErrorExportar] = useState<string | null>(null);
  const [exportando, setExportando] = useState(false);

  const catalogos = useQuery({ queryKey: ['catalogos'], queryFn: traerCatalogos, staleTime: 5 * 60_000 });
  const esPreop = filtros.tipo === 'preoperacional';
  const esViajes = filtros.tipo === 'viajes';
  const esTanqueos = filtros.tipo === 'tanqueos';
  const pagina = useQuery<{ filas: ReporteDiarioFila[] | PreoperacionalFila[] | ViajeFila[] | TanqueoFila[]; total: number }>({
    queryKey: ['reportes', filtros],
    queryFn: () =>
      esPreop
        ? traerPaginaPreop(filtros)
        : esViajes
          ? traerPaginaViajes(filtros)
          : esTanqueos
            ? traerPaginaTanqueos(filtros)
            : traerPagina(filtros),
    // Lo anterior queda a la vista mientras llega lo nuevo, salvo al cambiar de
    // tipo: sus filas traen otros datos y la tabla nueva fallaría al pintarlas.
    placeholderData: (previo, consulta) => mismoTipo(consulta?.queryKey, filtros) ? previo : undefined,
  });

  const { register, reset, control, subscribe } = useForm<FormFiltros>({ defaultValues: aFormulario(filtros) });
  const tipoElegido = useWatch({ control, name: 'tipo' });
  const claveUrl = params.toString();
  // Si la URL cambia (atrás/adelante del navegador), el formulario la sigue.
  useEffect(() => reset(aFormulario(filtrosDesdeUrl(new URLSearchParams(claveUrl)))), [claveUrl, reset]);

  // Filtra solo, sin botón: lo que la persona cambia pasa a la URL (y la URL
  // trae los datos) tras una pausa corta. El reset de arriba no cuenta como
  // cambio, así que atrás/adelante no se pisa.
  const urlActual = useRef(claveUrl);
  useEffect(() => {
    urlActual.current = claveUrl;
  }, [claveUrl]);
  useEffect(() => {
    let espera: ReturnType<typeof setTimeout> | undefined;
    const dejar = subscribe({
      formState: { values: true },
      callback: ({ values, type }) => {
        if (type !== 'change') return;
        const form = { ...values };
        clearTimeout(espera);
        espera = setTimeout(() => {
          if (cambiaronFiltros(form, filtrosDesdeUrl(new URLSearchParams(urlActual.current)))) {
            setParams(urlDelFormulario(form));
          }
        }, ESPERA_FILTRO_MS);
      },
    });
    return () => {
      clearTimeout(espera);
      dejar();
    };
  }, [subscribe, setParams]);

  const irAPagina = (n: number) => setParams(filtrosAUrl({ ...filtros, pagina: n }));

  async function exportar() {
    setErrorExportar(null);
    setExportando(true);
    try {
      const hoy = new Date().toLocaleDateString('en-CA', { timeZone: 'America/Bogota' });
      if (esPreop) {
        await descargarExcelPreop(await traerTodoPreop(filtros), `preoperacional_${hoy}.xlsx`);
      } else if (esTanqueos) {
        await descargarExcelTanqueos(await traerTodoTanqueos(filtros), `tanqueos_${hoy}.xlsx`, await traerCampos());
      } else if (esViajes) {
        await descargarExcelViajes(await traerTodoViajes(filtros), `viajes_${hoy}.xlsx`, await traerCampos());
      } else {
        await descargarExcel(await traerTodo(filtros), `control-diario_${hoy}.xlsx`, await traerCampos());
      }
    } catch (e) {
      setErrorExportar(mensajeClaro(e));
    } finally {
      setExportando(false);
    }
  }

  const total = pagina.data?.total ?? 0;
  const paginas = Math.max(1, Math.ceil(total / POR_PAGINA));

  return (
    <>
      <main className="p-6">
        <AvisosEnvio />
        <PedidosCorreccion />
        <PedidosCombustible />
        {!esPreop && !esViajes && !esTanqueos && <ControlesFaltantes />}
        {esViajes && <CrearReporte key="viaje" tipo="viaje" />}
        {esTanqueos && <CrearReporte key="tanqueo" tipo="tanqueo" />}
        {/*
          Filtros a la izquierda (los que dependen del tipo van al final) y
          acciones en un bloque fijo a la derecha: los botones no se mueven
          aunque aparezca o desaparezca un filtro. Ver docs/guia-ui.md.
        */}
        <form onSubmit={(e) => e.preventDefault()} className="flex items-start gap-4 rounded-lg bg-white p-4 shadow-sm">
          <div className="flex flex-1 flex-wrap items-end gap-3">
            <Campo etiqueta="Tipo">
              <Lista {...register('tipo')} className={entrada}>
                {Object.entries(TIPOS_REPORTE).map(([valor, t]) => (
                  <option key={valor} value={valor}>{t.etiqueta}</option>
                ))}
              </Lista>
            </Campo>
            <Selector etiqueta="Obra" opciones={catalogos.data?.obras} {...register('obra')} />
            <Selector etiqueta="Equipo" opciones={catalogos.data?.equipos} {...register('equipo')} />
            <Selector etiqueta="Persona" opciones={catalogos.data?.personas} {...register('persona')} />
            <Campo etiqueta="Desde">
              <input type="date" {...register('desde')} className={entrada} />
            </Campo>
            <Campo etiqueta="Hasta">
              <input type="date" {...register('hasta')} className={entrada} />
            </Campo>
            {tipoElegido === 'preoperacional' && (
              <Campo etiqueta="Vo.Bo.">
                <Lista {...register('vobo')} className={entrada}>
                  <option value="">Todos</option>
                  <option value="pendiente">Pendientes</option>
                  <option value="dado">Con Vo.Bo.</option>
                </Lista>
              </Campo>
            )}
            {tipoElegido === 'tanqueos' && (
              <Campo etiqueta="Quién pagó">
                <Lista {...register('pago')} className={entrada}>
                  <option value="">Todos</option>
                  <option value="hyn">H&N</option>
                  <option value="por_cobrar">Por cobrar</option>
                  <option value="sin_marcar">Sin marcar</option>
                </Lista>
              </Campo>
            )}
          </div>
          <div className="flex shrink-0 flex-col items-end gap-1 pt-6">
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => setParams(new URLSearchParams())}
                className="rounded-md px-3 py-2 text-slate-600 hover:bg-slate-100"
              >
                Limpiar
              </button>
              <button
                type="button"
                onClick={exportar}
                disabled={exportando || total === 0}
                className="w-40 rounded-md border border-emerald-700 px-4 py-2 text-emerald-800 hover:bg-emerald-50 disabled:opacity-50"
              >
                {exportando ? 'Exportando…' : 'Exportar a Excel'}
              </button>
            </div>
            {errorExportar && <p className="max-w-xs text-sm text-red-600">{errorExportar}</p>}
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
              key={params.get('abrir') ?? ''}
              filas={pagina.data.filas as PreoperacionalFila[]}
              atenuada={pagina.isPlaceholderData}
            />
          ) : esTanqueos ? (
            <TablaTanqueos key={claveUrl} filas={pagina.data.filas as TanqueoFila[]} filtros={filtros} atenuada={pagina.isPlaceholderData} />
          ) : esViajes ? (
            <TablaViajes key={params.get('abrir') ?? ''} filas={pagina.data.filas as ViajeFila[]} filtros={filtros} atenuada={pagina.isPlaceholderData} />
          ) : (
            <TablaControlDiario key={params.get('abrir') ?? ''} filas={pagina.data.filas as ReporteDiarioFila[]} atenuada={pagina.isPlaceholderData} />
          )}
        </section>

        {total > 0 && (
          <nav className="mt-3 flex items-center justify-between text-sm text-slate-600">
            <span>{total} {esPreop ? 'preoperacionales' : esViajes ? 'viajes' : esTanqueos ? 'tanqueos' : 'reportes'}</span>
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
    </>
  );
}

const entrada = 'mt-1 rounded-md border border-slate-300 bg-white px-2 py-1.5';
const paso = 'rounded-md border px-3 py-1 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';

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
      <Lista {...select} className={`${entrada} min-w-40`}>
        <option value="">Todas</option>
        {opciones?.map((o) => (
          <option key={o.id} value={o.id}>{o.etiqueta}</option>
        ))}
      </Lista>
    </Campo>
  );
}
