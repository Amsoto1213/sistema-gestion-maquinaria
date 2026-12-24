import { keepPreviousData, useQuery } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router';
import { Lista } from '../marco/Lista';
import { traerObras } from '../catalogos/catalogos';
import { FilaClic } from '../marco/Fila';
import { ESTADOS_EQUIPO } from '../novedades/novedades';
import { conteoEstados, equiposConProblema, haceCuanto, textoVence, traerTablero, type Pendiente } from './hoy';

const entrada = 'rounded-md border border-slate-300 px-2 py-1 text-sm';
const fechaLarga = new Intl.DateTimeFormat('es-CO', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' });
const fechaCorta = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', timeZone: 'UTC' });

function Bloque({ titulo, enlace, children }: { titulo: string; enlace?: { a: string; texto: string }; children: ReactNode }) {
  return (
    <section className="rounded-lg bg-white p-5 shadow-sm">
      <div className="flex items-baseline gap-3">
        <h2 className="flex-1 text-base font-semibold">{titulo}</h2>
        {enlace && (
          <Link to={enlace.a} className="shrink-0 text-sm text-indigo-700 hover:underline">
            {enlace.texto}
          </Link>
        )}
      </div>
      <div className="mt-3">{children}</div>
    </section>
  );
}

function Vacio({ texto }: { texto: string }) {
  return <p className="text-sm text-emerald-700">{texto}</p>;
}

function ListaPendientes({ titulo, personas, vacio }: { titulo: string; personas: Pendiente[]; vacio: string }) {
  return (
    <div>
      <h3 className="text-sm font-medium">
        {titulo} <span className="text-slate-500">({personas.length})</span>
      </h3>
      {personas.length === 0 ? (
        <Vacio texto={vacio} />
      ) : (
        <ul className="mt-1 divide-y text-sm">
          {personas.map((p) => (
            <li key={`${p.persona}-${p.equipo}`} className="flex gap-2 py-1">
              <span className="flex-1">
                {p.persona} <span className="text-xs text-slate-500">{[p.equipo, p.obra].filter(Boolean).join(' · ')}</span>
              </span>
              {p.telefono && <span className="shrink-0 font-mono text-xs text-slate-500">{p.telefono}</span>}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

/** HU-22: el día de la flota en una pantalla. Es la página de inicio del panel; se refresca sola cada minuto. */
export function HoyPage() {
  const [params, setParams] = useSearchParams();
  const ir = useNavigate();
  const obra = params.get('obra') ?? '';
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const t = useQuery({
    queryKey: ['tablero-hoy', obra],
    queryFn: () => traerTablero(obra),
    refetchInterval: 60_000,
    placeholderData: keepPreviousData,
  });

  return (
    <main className="space-y-4 p-6">
      <div className="flex flex-wrap items-end gap-3">
        <div className="flex-1">
          <h2 className="text-lg font-semibold">Hoy</h2>
          {t.data && <p className="text-sm text-slate-500 first-letter:uppercase">{fechaLarga.format(new Date(t.data.fecha))}</p>}
        </div>
        <label className="shrink-0 text-sm">
          Obra
          <Lista
            className={`${entrada} block w-56`}
            value={obra}
            onChange={(e) => setParams(e.target.value ? new URLSearchParams({ obra: e.target.value }) : new URLSearchParams())}
          >
            <option value="">Todas</option>
            {(obras.data ?? [])
              .filter((o) => o.activa)
              .map((o) => (
                <option key={o.id} value={o.id}>
                  {o.nombre}
                </option>
              ))}
          </Lista>
        </label>
      </div>

      {t.isPending ? (
        <p className="text-sm text-slate-500">Cargando…</p>
      ) : t.isError ? (
        <p className="text-sm text-red-600">{t.error.message}</p>
      ) : (
        <>
          <Bloque titulo="Equipos" enlace={{ a: '/equipos', texto: 'Ver todos' }}>
            <div className="flex flex-wrap gap-2">
              {conteoEstados(t.data.equipos).map(({ estado, n }) => (
                <span key={estado} className={`rounded px-2 py-1 text-sm ${ESTADOS_EQUIPO[estado].clase} ${n === 0 ? 'opacity-40' : ''}`}>
                  {ESTADOS_EQUIPO[estado].etiqueta}: <strong>{n}</strong>
                </span>
              ))}
            </div>
            {equiposConProblema(t.data.equipos).length === 0 ? (
              <div className="mt-3">
                <Vacio texto="Todos los equipos están operativos." />
              </div>
            ) : (
              <table className="mt-3 w-full text-sm">
                <tbody>
                  {equiposConProblema(t.data.equipos).map((e) => (
                    <FilaClic key={e.id} alAbrir={() => void ir(`/equipos?ver=${e.id}`)} className="border-b last:border-0">
                      <td className="w-36 py-1.5 pr-3 pl-3">
                        <span className={`rounded px-2 py-0.5 text-xs ${ESTADOS_EQUIPO[e.estado].clase}`}>{ESTADOS_EQUIPO[e.estado].etiqueta}</span>
                      </td>
                      <td className="py-1.5 pr-3 font-mono font-medium">
                        <Link to={`/equipos?ver=${e.id}`} title="Ver su historial" className="text-indigo-700 hover:underline">
                          {e.codigo}
                        </Link>
                      </td>
                      <td className="py-1.5 pr-3">{e.tipo}</td>
                      <td className="py-1.5 pr-3">{e.obra ?? '—'}</td>
                      <td className="py-1.5 pr-3">{e.operador ?? '—'}</td>
                      <td className="w-20 py-1.5 pr-3 text-right">
                        {e.estado === 'no_apto' && (
                          <Link to={`/novedades?ver=${e.id}`} className="text-indigo-700 hover:underline">
                            Liberar
                          </Link>
                        )}
                      </td>
                    </FilaClic>
                  ))}
                </tbody>
              </table>
            )}
          </Bloque>

          <Bloque titulo="Quién no ha reportado hoy">
            <div className="grid gap-6 md:grid-cols-2">
              <ListaPendientes titulo="Sin preoperacional" personas={t.data.sin_preoperacional} vacio="Todos enviaron el preoperacional." />
              <ListaPendientes
                titulo="Sin control diario (lo mandan al terminar)"
                personas={t.data.sin_control_diario}
                vacio="Todos enviaron el control diario."
              />
            </div>
          </Bloque>

          <div className="grid gap-4 lg:grid-cols-2">
            <Bloque titulo={`Novedades abiertas (${t.data.novedades.abiertas})`} enlace={{ a: '/novedades', texto: 'Ir a Novedades' }}>
              <p className="text-sm">
                <span className={t.data.novedades.vencidas > 0 ? 'font-semibold text-red-600' : ''}>{t.data.novedades.vencidas} vencidas</span>
                {' · '}
                {t.data.novedades.criticas} críticas
              </p>
              {t.data.novedades.lista.length === 0 ? (
                <Vacio texto="No hay novedades abiertas." />
              ) : (
                <ul className="mt-2 divide-y text-sm">
                  {t.data.novedades.lista.slice(0, 8).map((n) => (
                    <li key={n.id}>
                      <Link to={`/novedades?ver=${n.id}`} title="Ver la novedad" className="fila-clic flex gap-2 px-3 py-1.5">
                        <span className="w-16 shrink-0 font-mono font-medium">{n.equipo}</span>
                        <span className="flex-1">
                          {n.item}
                          {n.critico && <span className="ml-1 text-xs font-semibold text-red-600">crítica</span>}
                        </span>
                        <span className={`shrink-0 text-xs ${n.vencida ? 'font-semibold text-red-600' : 'text-slate-500'}`}>
                          {textoVence(n.vence_en) ?? haceCuanto(n.abierta_en)}
                        </span>
                      </Link>
                    </li>
                  ))}
                </ul>
              )}
            </Bloque>

            <Bloque
              titulo={`Preoperacionales sin Vo.Bo. (${t.data.vobo_pendientes.total})`}
              enlace={{ a: '/reportes?tipo=preoperacional&vobo=pendiente', texto: 'Dar Vo.Bo.' }}
            >
              {t.data.vobo_pendientes.restringidos > 0 && (
                <p className="text-sm font-semibold text-amber-800">{t.data.vobo_pendientes.restringidos} restringidos esperan su Vo.Bo.</p>
              )}
              {t.data.vobo_pendientes.lista.length === 0 ? (
                <Vacio texto="No hay preoperacionales pendientes de Vo.Bo." />
              ) : (
                <ul className="mt-2 divide-y text-sm">
                  {t.data.vobo_pendientes.lista.slice(0, 8).map((p) => (
                    <li key={p.id}>
                      <Link
                        to={`/reportes?tipo=preoperacional&desde=${p.fecha}&hasta=${p.fecha}&abrir=${p.id}`}
                        title="Ver el preoperacional"
                        className="fila-clic flex gap-2 px-3 py-1.5"
                      >
                        <span className="w-16 shrink-0 text-slate-500">{fechaCorta.format(new Date(p.fecha))}</span>
                        <span className="w-16 shrink-0 font-mono font-medium">{p.equipo}</span>
                        <span className="flex-1">{p.operador}</span>
                        <span className={`shrink-0 text-xs ${p.concepto === 'RESTR' ? 'font-semibold text-amber-800' : p.concepto === 'NO_APTO' ? 'font-semibold text-red-600' : 'text-slate-500'}`}>
                          {p.concepto === 'NO_APTO' ? 'NO APTO' : p.concepto === 'RESTR' ? 'RESTR.' : 'APTO'}
                        </span>
                      </Link>
                    </li>
                  ))}
                </ul>
              )}
            </Bloque>

            <Bloque titulo="Controles diarios sin firma de la obra" enlace={{ a: '/reportes', texto: 'Ver reportes' }}>
              {t.data.firma_pendientes.total === 0 ? (
                <Vacio texto="Todos los controles diarios tienen la firma de la obra." />
              ) : (
                <p className="text-sm">
                  <strong>{t.data.firma_pendientes.total}</strong> {t.data.firma_pendientes.total === 1 ? 'espera' : 'esperan'} la firma del representante
                  {t.data.firma_pendientes.mas_viejo && `; el más viejo es del ${fechaCorta.format(new Date(t.data.firma_pendientes.mas_viejo))}`}.
                </p>
              )}
            </Bloque>

            <Bloque titulo={`Pedidos de combustible (${t.data.solicitudes.length})`} enlace={{ a: '/reportes?tipo=tanqueos', texto: 'Ver tanqueos' }}>
              {t.data.solicitudes.length === 0 ? (
                <Vacio texto="No hay pedidos de combustible pendientes." />
              ) : (
                <ul className="divide-y text-sm">
                  {t.data.solicitudes.map((s) => (
                    <li key={s.id} className="flex gap-2 py-1.5">
                      <span className="w-16 shrink-0 font-mono font-medium">{s.equipo}</span>
                      <span className="flex-1">
                        {s.solicitante}
                        {s.nota && <span className="block text-xs text-slate-500">{s.nota}</span>}
                      </span>
                      <span className="shrink-0 text-xs text-slate-500">
                        {[s.obra, haceCuanto(s.capturado_en)].filter(Boolean).join(' · ')}
                      </span>
                    </li>
                  ))}
                </ul>
              )}
            </Bloque>
          </div>
        </>
      )}
    </main>
  );
}
