import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { Fragment, useEffect, useRef, useState, type ReactNode } from 'react';
import { useForm } from 'react-hook-form';
import { useSearchParams } from 'react-router';
import { Lista } from '../marco/Lista';
import { BotonDetalle, FilaClic } from '../marco/Fila';
import { traerCatalogos } from '../reportes/consulta';
import { horaColombia } from '../reportes/formato';
import { FotosNovedad } from './FotosNovedad';
import {
  CLAVES,
  POR_PAGINA,
  RESULTADOS,
  filtrosAUrl,
  filtrosDesdeUrl,
  resultadoDe,
  textoDecision,
  textoOrigen,
  tituloNovedad,
  traerHistorial,
  type FiltrosHistorial,
  type FormHistorial,
  type NovedadRegistro,
  type Resultado,
} from './historial';

const ESPERA_FILTRO_MS = 400;
const entrada = 'mt-1 rounded-md border bg-white px-2 py-1.5';
const COLOR: Record<Resultado, string> = {
  abierta: 'bg-amber-100 text-amber-900',
  corregida: 'bg-emerald-100 text-emerald-900',
  resuelta: 'bg-emerald-100 text-emerald-900',
  descartada: 'bg-slate-200 text-slate-700',
};

const aFormulario = (f: FiltrosHistorial) => Object.fromEntries(CLAVES.map((k) => [k, f[k] ?? ''])) as FormHistorial;

/** Todas las novedades, con lo que se decidió en cada una (HU-41). Filtra solo y los filtros van en la URL. */
export function HistorialNovedades() {
  const [params, setParams] = useSearchParams();
  const claveUrl = params.toString();
  const filtros = filtrosDesdeUrl(params);
  const catalogos = useQuery({ queryKey: ['catalogos'], queryFn: traerCatalogos, staleTime: 5 * 60_000 });
  const pagina = useQuery({
    queryKey: ['novedades-historial', filtros],
    queryFn: () => traerHistorial(filtros),
    placeholderData: keepPreviousData,
  });

  const { register, reset, subscribe } = useForm<FormHistorial>({ defaultValues: aFormulario(filtros) });
  useEffect(() => reset(aFormulario(filtrosDesdeUrl(new URLSearchParams(claveUrl)))), [claveUrl, reset]);
  const espera = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => {
    const dejar = subscribe({
      formState: { values: true },
      callback: ({ values, type }) => {
        if (type !== 'change') return;
        const form = { ...values };
        clearTimeout(espera.current);
        espera.current = setTimeout(() => setParams(filtrosAUrl(form)), ESPERA_FILTRO_MS);
      },
    });
    return () => {
      clearTimeout(espera.current);
      dejar();
    };
  }, [subscribe, setParams]);

  const total = pagina.data?.total ?? 0;
  const paginas = Math.max(1, Math.ceil(total / POR_PAGINA));

  return (
    <>
      <form onSubmit={(e) => e.preventDefault()} className="flex items-start gap-4 rounded-lg bg-white p-4 text-sm shadow-sm">
        <div className="flex flex-1 flex-wrap items-end gap-3">
          <Campo etiqueta="Equipo">
            <Lista {...register('equipo')} className={entrada}>
              <option value="">Todos</option>
              {catalogos.data?.equipos.map((e) => (
                <option key={e.id} value={e.id}>{e.etiqueta}</option>
              ))}
            </Lista>
          </Campo>
          <Campo etiqueta="De dónde viene">
            <Lista {...register('origen')} className={entrada}>
              <option value="">Todas</option>
              <option value="campo">Reportada en campo</option>
              <option value="preoperacional">Preoperacional</option>
            </Lista>
          </Campo>
          <Campo etiqueta="Resultado">
            <Lista {...register('resultado')} className={entrada}>
              <option value="">Todos</option>
              {Object.entries(RESULTADOS).map(([v, t]) => (
                <option key={v} value={v}>{t}</option>
              ))}
            </Lista>
          </Campo>
          <Campo etiqueta="Desde">
            <input type="date" {...register('desde')} className={entrada} />
          </Campo>
          <Campo etiqueta="Hasta">
            <input type="date" {...register('hasta')} className={entrada} />
          </Campo>
        </div>
        <button type="button" onClick={() => (clearTimeout(espera.current), setParams(filtrosAUrl({})))} className="mt-6 shrink-0 rounded-md px-3 py-2 text-slate-600 hover:bg-slate-100">
          Limpiar
        </button>
      </form>

      <section className="mt-4 overflow-x-auto rounded-lg bg-white shadow-sm">
        {pagina.isError ? (
          <p className="p-6 text-red-600">No se pudo cargar el historial. Revise la conexión.</p>
        ) : pagina.isPending ? (
          <p className="p-6 text-slate-500">Cargando…</p>
        ) : total === 0 ? (
          <p className="p-6 text-slate-500">No hay novedades con esos filtros.</p>
        ) : (
          <table className="w-full text-sm">
            <thead className="border-b text-left text-slate-600">
              <tr>
                {['', 'Fecha', 'Equipo', 'Novedad', 'De dónde viene', 'Quién reportó', 'Resultado'].map((t) => (
                  <th key={t} className="px-3 py-2 font-medium">{t}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {pagina.data.filas.map((n) => (
                <Fila key={n.id} n={n} />
              ))}
            </tbody>
          </table>
        )}
      </section>

      {total > 0 && (
        <div className="mt-3 flex items-center justify-between text-sm text-slate-600">
          <span>{total} {total === 1 ? 'novedad' : 'novedades'}</span>
          <div className="flex items-center gap-2">
            <Pagina texto="Anterior" activo={filtros.pagina > 1} ir={() => setParams(filtrosAUrl(filtros, filtros.pagina - 1))} />
            <span>Página {filtros.pagina} de {paginas}</span>
            <Pagina texto="Siguiente" activo={filtros.pagina < paginas} ir={() => setParams(filtrosAUrl(filtros, filtros.pagina + 1))} />
          </div>
        </div>
      )}
    </>
  );
}

function Fila({ n }: { n: NovedadRegistro }) {
  const [abierta, setAbierta] = useState(false);
  const alternar = () => setAbierta((v) => !v);
  const resultado = resultadoDe(n);
  const datos: [string, string | null | undefined][] = [
    ['Obra', n.obra?.nombre ?? n.apertura?.obra?.nombre],
    ['Detalle', n.item ? n.descripcion : null],
    ['Reportada', n.veces_reportada > 1 ? `${n.veces_reportada} veces` : null],
    ['Bloqueó el equipo', n.bloqueada_en ? horaColombia(n.bloqueada_en) : null],
    ['Qué se decidió', n.estado === 'cerrada' ? textoDecision(n) : null],
    ['Cerrada', n.cerrada_en ? [horaColombia(n.cerrada_en), n.cierra?.nombre].filter(Boolean).join(' · ') : null],
  ];
  return (
    <Fragment>
      <FilaClic alAbrir={alternar} abierta={abierta} className="border-b">
        <td className="px-3 py-2"><BotonDetalle abierto={abierta} alternar={alternar} /></td>
        <td className="px-3 py-2 whitespace-nowrap">{horaColombia(n.abierta_en)}</td>
        <td className="px-3 py-2 font-medium whitespace-nowrap">{n.equipo?.codigo}</td>
        <td className="max-w-md px-3 py-2"><p className="line-clamp-2">{tituloNovedad(n)}</p></td>
        <td className="px-3 py-2">{textoOrigen(n)}</td>
        <td className="px-3 py-2">{n.reporta?.nombre ?? n.apertura?.operador?.nombre ?? '—'}</td>
        <td className="px-3 py-2"><span className={`rounded px-2 py-0.5 text-xs font-semibold ${COLOR[resultado]}`}>{RESULTADOS[resultado]}</span></td>
      </FilaClic>
      {abierta && (
        <tr className="border-b bg-slate-50">
          <td />
          <td colSpan={6} className="space-y-1 px-3 py-3">
            {!n.item && <p className="font-medium">{n.descripcion}</p>}
            {datos.map(([etiqueta, valor]) => valor && (
              <p key={etiqueta}><span className="text-slate-500">{etiqueta}:</span> {valor}</p>
            ))}
            {n.origen === 'campo' && n.client_id && <FotosNovedad clientId={n.client_id} />}
          </td>
        </tr>
      )}
    </Fragment>
  );
}

function Campo({ etiqueta, children }: { etiqueta: string; children: ReactNode }) {
  return <label className="flex flex-col text-slate-600">{etiqueta}{children}</label>;
}

function Pagina({ texto, activo, ir }: { texto: string; activo: boolean; ir: () => void }) {
  return (
    <button type="button" disabled={!activo} onClick={ir} className="w-24 rounded-md border bg-white px-3 py-1 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40">
      {texto}
    </button>
  );
}
