import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { Link, useSearchParams } from 'react-router';
import { Lista } from '../marco/Lista';
import { Comprobantes } from '../comprobantes/Comprobantes';
import { diasSinReporte, recibosDe } from '../comprobantes/comprobantes';
import { hoyColombia, num, pesos } from '../rendimiento/rendimiento';
import { traerCatalogos } from '../reportes/consulta';
import { fechaCorta } from '../reportes/formato';
import { errorFiltros, filtrosGeneral, traerGeneral, type FiltrosGeneral } from './consulta';
import { descargarBloques } from './excel';
import { calcular, hojasGeneral } from './general';
import { TablaBloque } from './TablaBloque';
import { mensajeClaro } from '../../lib/errores';

const entrada = 'rounded-md border border-slate-300 px-2 py-1 text-sm';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50';
const botonPrincipal = 'w-40 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';
const ESPERA_FILTRO_MS = 400;

function Kpi({ titulo, valor, nota }: { titulo: string; valor: string; nota?: string }) {
  return (
    <div className="rounded-lg bg-white p-4 shadow-sm">
      <p className="text-xs text-slate-500">{titulo}</p>
      <p className="mt-1 text-xl font-semibold">{valor}</p>
      {nota && <p className="mt-1 text-xs text-slate-500">{nota}</p>}
    </div>
  );
}

/** HU-35: reporte general de una obra o una máquina, para revisar y para armar la cuenta de cobro. */
export function GeneralPage() {
  const [params, setParams] = useSearchParams();
  const filtros = filtrosGeneral(params);
  const [form, setForm] = useState<FiltrosGeneral>(filtros);
  const [hojaElegida, setHojaElegida] = useState('Resumen');
  const [comprobantes, setComprobantes] = useState(false);
  const [exportando, setExportando] = useState(false);
  const [errorExportar, setErrorExportar] = useState<string | null>(null);
  const catalogos = useQuery({ queryKey: ['catalogos'], queryFn: traerCatalogos, staleTime: 5 * 60_000 });
  const problema = errorFiltros(filtros);
  const datos = useQuery({
    queryKey: ['general', filtros],
    queryFn: () => traerGeneral(filtros),
    enabled: problema === null,
    placeholderData: keepPreviousData,
  });

  const clave = params.toString();
  // Si la URL cambia (atrás/adelante), el formulario la sigue.
  const [claveVista, setClaveVista] = useState(clave);
  if (clave !== claveVista) {
    setClaveVista(clave);
    setForm(filtrosGeneral(new URLSearchParams(clave)));
  }
  // Filtros sin botón: tras una pausa corta pasan a la URL (guía de UI §2).
  useEffect(() => {
    const espera = setTimeout(() => {
      const a = filtrosGeneral(new URLSearchParams(clave));
      if (form.desde === a.desde && form.hasta === a.hasta && form.obra === a.obra && form.equipo === a.equipo) return;
      if (!/^\d{4}-\d{2}-\d{2}$/.test(form.desde) || !/^\d{4}-\d{2}-\d{2}$/.test(form.hasta)) return;
      const p = new URLSearchParams({ desde: form.desde, hasta: form.hasta });
      if (form.obra) p.set('obra', form.obra);
      if (form.equipo) p.set('equipo', form.equipo);
      setParams(p);
    }, ESPERA_FILTRO_MS);
    return () => clearTimeout(espera);
  }, [form, clave, setParams]);

  const g = problema === null && datos.data ? calcular(datos.data, hoyColombia()) : null;
  const hojas = g && datos.data ? hojasGeneral(datos.data, g) : [];
  const hoja = hojas.find((h) => h.nombre === hojaElegida) ?? hojas[0];
  const vacio = g !== null && g.controles.length + g.tanqueos.length + g.viajes.length === 0;
  const nombreObra = catalogos.data?.obras.find((o) => o.id === filtros.obra)?.etiqueta;
  const nombreEquipo = catalogos.data?.equipos.find((e) => e.id === filtros.equipo)?.etiqueta;
  const alcance = [nombreObra && `Obra ${nombreObra}`, nombreEquipo].filter(Boolean).join(' · ');

  const urlCobro = new URLSearchParams(Object.entries(filtros).filter(([, v]) => v !== '')).toString();

  const nombreArchivo = (nombreEquipo?.split(' ')[0] ?? nombreObra ?? 'general').replace(/[^\p{L}\p{N}-]+/gu, '_');

  async function exportar() {
    setErrorExportar(null);
    setExportando(true);
    try {
      await descargarBloques(
        hojas,
        (hoja) => `Reporte general: ${hoja}`,
        `${alcance} · Del ${fechaCorta(filtros.desde)} al ${fechaCorta(filtros.hasta)}`,
        `reporte-general_${nombreArchivo}_${filtros.desde}_${filtros.hasta}.xlsx`,
        ['Elaboró', 'Revisó'],
      );
    } catch (e) {
      setErrorExportar(mensajeClaro(e));
    } finally {
      setExportando(false);
    }
  }

  return (
    <main className="space-y-4 p-6">
      <form onSubmit={(e) => e.preventDefault()} className="rounded-lg bg-white p-4 shadow-sm">
        <div className="flex items-start gap-4">
          <div className="flex flex-1 flex-wrap items-end gap-3">
            <label className="text-sm">
              Obra
              <Lista className={`${entrada} block`} value={form.obra} onChange={(e) => setForm({ ...form, obra: e.target.value })}>
                <option value="">Todas</option>
                {(catalogos.data?.obras ?? []).map((o) => <option key={o.id} value={o.id}>{o.etiqueta}</option>)}
              </Lista>
            </label>
            <label className="text-sm">
              Máquina
              <Lista className={`${entrada} block`} value={form.equipo} onChange={(e) => setForm({ ...form, equipo: e.target.value })}>
                <option value="">Todas</option>
                {(catalogos.data?.equipos ?? []).map((o) => <option key={o.id} value={o.id}>{o.etiqueta}</option>)}
              </Lista>
            </label>
            <label className="text-sm">
              Desde
              <input type="date" className={`${entrada} block`} value={form.desde} onChange={(e) => setForm({ ...form, desde: e.target.value })} />
            </label>
            <label className="text-sm">
              Hasta
              <input type="date" className={`${entrada} block`} value={form.hasta} onChange={(e) => setForm({ ...form, hasta: e.target.value })} />
            </label>
          </div>
          <div className="flex shrink-0 items-end gap-2 self-end">
            {problema === null && (
              <button type="button" className={botonSecundario} aria-expanded={comprobantes} onClick={() => setComprobantes(!comprobantes)}>
                Comprobantes
              </button>
            )}
            {problema === null && (
              <Link to={`/cuentas/nueva?${urlCobro}`} className={botonSecundario}>
                Hacer cuenta de cobro
              </Link>
            )}
            <button type="button" className={botonPrincipal} disabled={exportando || hojas.length === 0 || datos.isPlaceholderData} onClick={exportar}>
              {exportando ? 'Exportando…' : 'Exportar a Excel'}
            </button>
          </div>
        </div>
        {errorExportar && <p className="mt-2 text-right text-sm text-red-600">{errorExportar}</p>}
      </form>

      {problema ? (
        <p className="text-sm text-slate-500">{problema}</p>
      ) : datos.isPending ? (
        <p className="text-sm text-slate-500">Armando el reporte…</p>
      ) : datos.isError ? (
        <p className="text-sm text-red-600">No se pudo armar el reporte. {datos.error.message}</p>
      ) : g && hoja ? (
        <div className={`space-y-4 ${datos.isPlaceholderData ? 'opacity-50' : ''}`}>
          <div className="grid gap-3 sm:grid-cols-5">
            <Kpi titulo="Horas trabajadas" valor={num(g.horas, 1)} nota={`${g.controles.length} controles diarios`} />
            <Kpi titulo="Galones" valor={num(g.pago.total.galones, 3)} nota={g.pago.total.sinValor > 0 ? `${g.pago.total.tanqueos} tanqueos, ${g.pago.total.sinValor} sin precio` : `${g.pago.total.tanqueos} tanqueos`} />
            <Kpi titulo="Combustible" valor={pesos(g.pago.total.valor)} nota={g.pago.sinMarcar.tanqueos > 0 ? `${pesos(g.pago.porCobrar.valor)} por cobrar; falta marcar quién pagó ${g.pago.sinMarcar.tanqueos}` : `${pesos(g.pago.porCobrar.valor)} por cobrar`} />
            <Kpi titulo="Viajes" valor={num(g.viajes.length, 0)} />
            <Kpi titulo="Recibos por buscar" valor={num(g.buscar.length, 0)} nota="Días sin registro o por revisar" />
          </div>
          {comprobantes && !datos.isPlaceholderData && (
            <Comprobantes
              key={clave}
              recibos={recibosDe(g)}
              sinReporte={diasSinReporte(g, datos.data?.enOtraObra)}
              archivo={`comprobantes_${nombreArchivo}_${filtros.desde}_${filtros.hasta}`}
            />
          )}
          {vacio && <p className="text-sm text-slate-500">No hay reportes en ese periodo.</p>}
          <section className="rounded-lg bg-white p-5 shadow-sm">
            <div className="flex flex-wrap gap-1 border-b pb-2 text-sm" role="tablist">
              {hojas.map((h) => (
                <button
                  key={h.nombre}
                  type="button"
                  role="tab"
                  aria-selected={h === hoja}
                  className={`rounded-md px-3 py-1 ${h === hoja ? 'bg-indigo-50 font-medium text-indigo-800' : 'text-slate-600 hover:bg-slate-100'}`}
                  onClick={() => setHojaElegida(h.nombre)}
                >
                  {h.nombre}
                </button>
              ))}
            </div>
            <div className="mt-4 space-y-6">
              {hoja.bloques.map((b, i) => <TablaBloque key={`${hoja.nombre}${i}`} b={b} />)}
            </div>
          </section>
          <p className="text-xs text-slate-500">Los reportes anulados no cuentan; los que están a revisar sí. El Excel trae estas mismas hojas.</p>
        </div>
      ) : null}
    </main>
  );
}
