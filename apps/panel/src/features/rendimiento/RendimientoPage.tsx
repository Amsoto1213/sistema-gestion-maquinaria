import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useEffect, useState, type ReactNode } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router';
import { Lista } from '../marco/Lista';
import { traerObras } from '../catalogos/catalogos';
import { FilaClic } from '../marco/Fila';
import { descargarHoja } from '../reportes/excel';
import {
  agrupar,
  COLUMNAS_EXCEL_RENDIMIENTO,
  diferenciaHora,
  filasExcelRendimiento,
  filtrosRendimiento,
  marcaEstimado,
  num,
  pesos,
  porcentaje,
  totales,
  traerRendimiento,
  urlReportes,
  type FilaRendimiento,
  type FiltrosRendimiento,
} from './rendimiento';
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

const th = 'py-2 pr-3 text-right font-medium';
const td = 'py-2 pr-3 text-right tabular-nums';

function Equipo({ f, a }: { f: FilaRendimiento; a: string }) {
  return (
    <td className="py-2 pr-3 pl-3">
      <Link to={a} title="Ver sus reportes" className="font-mono font-medium text-indigo-700 hover:underline">
        {f.codigo}
      </Link>
      {f.a_revisar > 0 && (
        <span className="ml-2 rounded bg-amber-100 px-1.5 text-xs text-amber-800" title="Reportes del periodo que están a revisar">
          {f.a_revisar} a revisar
        </span>
      )}
      <span className="block text-xs text-slate-500">{[f.tipo_nombre, f.obra].filter(Boolean).join(' · ')}</span>
    </td>
  );
}

function Grupo({ titulo, nota, children }: { titulo: string; nota: string; children: ReactNode }) {
  return (
    <section className="rounded-lg bg-white p-5 shadow-sm">
      <h2 className="text-base font-semibold">{titulo}</h2>
      <p className="mt-1 text-sm text-slate-500">{nota}</p>
      <div className="mt-3 overflow-x-auto">{children}</div>
    </section>
  );
}

function TablaHoras({ filas, filtros }: { filas: FilaRendimiento[]; filtros: FiltrosRendimiento }) {
  const ir = useNavigate();
  return (
    <table className="w-full text-sm">
      <thead className="border-b text-left text-xs text-slate-500">
        <tr>
          <th className="py-2 pr-3 pl-3 font-medium">Equipo</th>
          <th className={th}>Horas</th>
          <th className={th}>Galones</th>
          <th className={th}>Gal/h</th>
          <th className={th}>Costo combustible</th>
          <th className={th}>Costo por hora</th>
          <th className={th}>Valor hora cobrado</th>
          <th className={th}>Diferencia por hora</th>
          <th className={th}>Utilización</th>
          <th className={th}>Días standby · novedad</th>
        </tr>
      </thead>
      <tbody>
        {filas.map((f) => {
          const dif = diferenciaHora(f);
          return (
            <FilaClic key={f.equipo_id} alAbrir={() => void ir(urlReportes(f, filtros))} className="border-b last:border-0">
              <Equipo f={f} a={urlReportes(f, filtros)} />
              <td className={td}>{num(f.horas, 1)}</td>
              <td className={td}>{num(f.galones, 1)}</td>
              <td className={`${td} font-medium`}>{marcaEstimado(f, f.gal_hora)}{num(f.gal_hora)}</td>
              <td className={td}>
                {pesos(f.costo_combustible || null)}
                {f.galones_sin_costo > 0 && <span className="block text-xs text-amber-800">{num(f.galones_sin_costo, 1)} gal sin precio</span>}
              </td>
              <td className={`${td} font-medium`}>{marcaEstimado(f, f.costo_hora)}{pesos(f.costo_hora)}</td>
              <td className={td}>{pesos(f.tarifa_hora)}</td>
              <td className={`${td} ${dif !== null && dif < 0 ? 'text-red-600' : ''}`}>{pesos(dif)}</td>
              <td className={td}>{porcentaje(f.utilizacion)}</td>
              <td className={td}>
                {f.dias_standby} · {f.dias_novedad}
              </td>
            </FilaClic>
          );
        })}
      </tbody>
    </table>
  );
}

function TablaKm({ filas, filtros }: { filas: FilaRendimiento[]; filtros: FiltrosRendimiento }) {
  const ir = useNavigate();
  return (
    <table className="w-full text-sm">
      <thead className="border-b text-left text-xs text-slate-500">
        <tr>
          <th className="py-2 pr-3 pl-3 font-medium">Equipo</th>
          <th className={th}>Km</th>
          <th className={th}>Galones</th>
          <th className={th}>Km/gal</th>
          <th className={th}>Costo combustible</th>
          <th className={th}>Costo por km</th>
          <th className={th}>Viajes</th>
          <th className={th}>m³</th>
          <th className={th}>Ciclo promedio</th>
        </tr>
      </thead>
      <tbody>
        {filas.map((f) => (
          <FilaClic key={f.equipo_id} alAbrir={() => void ir(urlReportes(f, filtros))} className="border-b last:border-0">
            <Equipo f={f} a={urlReportes(f, filtros)} />
            <td className={td}>{num(f.km, 0)}</td>
            <td className={td}>{num(f.galones, 1)}</td>
            <td className={`${td} font-medium`}>{marcaEstimado(f, f.km_gal)}{num(f.km_gal)}</td>
            <td className={td}>
              {pesos(f.costo_combustible || null)}
              {f.galones_sin_costo > 0 && <span className="block text-xs text-amber-800">{num(f.galones_sin_costo, 1)} gal sin precio</span>}
            </td>
            <td className={`${td} font-medium`}>{marcaEstimado(f, f.costo_km)}{pesos(f.costo_km)}</td>
            <td className={td}>{f.viajes || '—'}</td>
            <td className={td}>{f.m3 ? num(f.m3, 1) : '—'}</td>
            <td className={td}>{f.ciclo_min !== null ? `${num(f.ciclo_min, 0)} min` : '—'}</td>
          </FilaClic>
        ))}
      </tbody>
    </table>
  );
}

function TablaMenores({ filas, filtros }: { filas: FilaRendimiento[]; filtros: FiltrosRendimiento }) {
  const ir = useNavigate();
  return (
    <table className="w-full text-sm">
      <thead className="border-b text-left text-xs text-slate-500">
        <tr>
          <th className="py-2 pr-3 pl-3 font-medium">Equipo</th>
          <th className={th}>Tanqueos</th>
          <th className={th}>Galones</th>
          <th className={th}>Gal/día</th>
          <th className={th}>Costo combustible</th>
        </tr>
      </thead>
      <tbody>
        {filas.map((f) => (
          <FilaClic key={f.equipo_id} alAbrir={() => void ir(urlReportes(f, filtros))} className="border-b last:border-0">
            <Equipo f={f} a={urlReportes(f, filtros)} />
            <td className={td}>{f.tanqueos}</td>
            <td className={td}>{num(f.galones, 1)}</td>
            <td className={`${td} font-medium`}>{num(f.gal_dia)}</td>
            <td className={td}>{pesos(f.costo_combustible || null)}</td>
          </FilaClic>
        ))}
      </tbody>
    </table>
  );
}

/**
 * HU-24: rendimiento por equipo y periodo. Todo sale de los reportes (horas del
 * control diario y galones de los tanqueos); nadie llena estos números. Los
 * cálculos están en SQL (rendimiento_equipos).
 */
export function RendimientoPage() {
  const [params, setParams] = useSearchParams();
  const filtros = filtrosRendimiento(params);
  const [form, setForm] = useState<FiltrosRendimiento>(filtros);
  const [exportando, setExportando] = useState(false);
  const [errorExportar, setErrorExportar] = useState<string | null>(null);
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const datos = useQuery({
    queryKey: ['rendimiento', filtros],
    queryFn: () => traerRendimiento(filtros),
    placeholderData: keepPreviousData,
  });

  const clave = params.toString();
  // Si la URL cambia (atrás/adelante), el formulario la sigue.
  const [claveVista, setClaveVista] = useState(clave);
  if (clave !== claveVista) {
    setClaveVista(clave);
    setForm(filtrosRendimiento(new URLSearchParams(clave)));
  }
  // Filtros sin botón: tras una pausa corta pasan a la URL (guía de UI §2).
  useEffect(() => {
    const espera = setTimeout(() => {
      const actual = filtrosRendimiento(new URLSearchParams(clave));
      if (form.desde === actual.desde && form.hasta === actual.hasta && form.obra === actual.obra) return;
      if (!/^\d{4}-\d{2}-\d{2}$/.test(form.desde) || !/^\d{4}-\d{2}-\d{2}$/.test(form.hasta)) return;
      const p = new URLSearchParams({ desde: form.desde, hasta: form.hasta });
      if (form.obra) p.set('obra', form.obra);
      setParams(p);
    }, ESPERA_FILTRO_MS);
    return () => clearTimeout(espera);
  }, [form, clave, setParams]);

  const filas = datos.data ?? [];
  const grupos = agrupar(filas);
  const t = totales(filas);

  async function exportar() {
    setErrorExportar(null);
    setExportando(true);
    try {
      await descargarHoja('Rendimiento', COLUMNAS_EXCEL_RENDIMIENTO, filasExcelRendimiento(filas),
        `rendimiento_${filtros.desde}_${filtros.hasta}.xlsx`);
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
              Desde
              <input type="date" className={`${entrada} block`} value={form.desde} onChange={(e) => setForm({ ...form, desde: e.target.value })} />
            </label>
            <label className="text-sm">
              Hasta
              <input type="date" className={`${entrada} block`} value={form.hasta} onChange={(e) => setForm({ ...form, hasta: e.target.value })} />
            </label>
            <label className="text-sm">
              Obra
              <Lista className={`${entrada} block`} value={form.obra} onChange={(e) => setForm({ ...form, obra: e.target.value })}>
                <option value="">Todas</option>
                {(obras.data ?? []).map((o) => (
                  <option key={o.id} value={o.id}>
                    {o.nombre}
                  </option>
                ))}
              </Lista>
            </label>
          </div>
          <div className="flex shrink-0 items-end gap-2 self-end">
            <button type="button" className={botonSecundario} onClick={() => setParams(new URLSearchParams())}>
              Este mes
            </button>
            <button type="button" className={botonPrincipal} disabled={exportando || filas.length === 0} onClick={exportar}>
              {exportando ? 'Exportando…' : 'Exportar a Excel'}
            </button>
          </div>
        </div>
        {errorExportar && <p className="mt-2 text-right text-sm text-red-600">{errorExportar}</p>}
      </form>

      {datos.isPending ? (
        <p className="text-sm text-slate-500">Calculando…</p>
      ) : datos.isError ? (
        <p className="text-sm text-red-600">{datos.error.message}</p>
      ) : (
        <>
          <div className="grid gap-3 sm:grid-cols-4">
            <Kpi titulo="Horas trabajadas" valor={num(t.horas, 1)} nota="Del control diario" />
            <Kpi titulo="Galones tanqueados" valor={num(t.galones, 1)} nota={t.sinCosto > 0 ? `${num(t.sinCosto, 1)} sin precio` : undefined} />
            <Kpi titulo="Costo de combustible" valor={pesos(t.costo)} nota="Galones × precio del galón" />
            <Kpi titulo="Valor de las horas cobradas" valor={pesos(t.cobrado)} nota="Horas × valor hora de cada máquina" />
          </div>

          {grupos.horas.length > 0 && (
            <Grupo
              titulo="Maquinaria por horas"
              nota="Gal/h de tanqueo a tanqueo: galones de cada tanqueo / horas del horómetro desde el anterior; el primer tanqueo de cada máquina es la base. Con ≈ es estimado (galones / horas del periodo) porque aún no hay dos tanqueos con horómetro. El costo por hora es solo combustible; al lado, lo que cobra H&N por hora."
            >
              <TablaHoras filas={grupos.horas} filtros={filtros} />
            </Grupo>
          )}
          {grupos.km.length > 0 && (
            <Grupo titulo="Volquetas y vehículos" nota="Km/gal de tanqueo a tanqueo: km del odómetro desde el tanqueo anterior / galones; con ≈ es estimado. Km = lectura mayor menos menor del periodo.">
              <TablaKm filas={grupos.km} filtros={filtros} />
            </Grupo>
          )}
          {grupos.menores.length > 0 && (
            <Grupo titulo="Equipos menores" nota="Sin horómetro: galones por día laborable del periodo (lunes a sábado).">
              <TablaMenores filas={grupos.menores} filtros={filtros} />
            </Grupo>
          )}
          {filas.length === 0 && <p className="text-sm text-slate-500">No hay equipos ni reportes en ese periodo.</p>}
          <p className="text-xs text-slate-500">
            Los reportes anulados no cuentan; los que están a revisar sí, y se señalan. Utilización = horas / (días de lunes a
            sábado × jornada de 8 horas).
          </p>
        </>
      )}
    </main>
  );
}
