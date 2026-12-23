import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router';
import { traerObras } from '../catalogos/catalogos';
import { FilaClic } from '../marco/Fila';
import { ESTADOS_EQUIPO } from '../novedades/novedades';
import { hoyColombia } from '../rendimiento/rendimiento';
import {
  armarEquipo,
  avisoCambio,
  cambiarActivo,
  cambiarOperador,
  desdeCambio,
  ESTADOS_MANUALES,
  ETIQUETA_UNIDAD,
  filtrarEquipos,
  formDesde,
  formVacio,
  guardarEquipo,
  proponerCodigo,
  traerEquipos,
  traerHistorial,
  traerNovedadesEquipo,
  diasAbierta,
  traerPersonasCampo,
  puedeManejar,
  traerTipos,
  type Equipo,
  type PersonaCampo,
  type FormEquipo,
  type Unidad,
} from './equipos';

const entrada = 'w-full rounded-md border border-slate-300 px-2 py-1 text-sm';
const botonPrincipal = 'w-32 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50';
const pesos = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 });

/** Ficha del equipo: la misma para crear y para editar. */
function FichaEquipo({ equipo, codigos, cerrar }: { equipo: Equipo | null; codigos: string[]; cerrar: () => void }) {
  const cliente = useQueryClient();
  const tipos = useQuery({ queryKey: ['tipos-equipo'], queryFn: traerTipos });
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const [f, setF] = useState<FormEquipo>(() => (equipo ? formDesde(equipo) : formVacio()));
  const [codigoTocado, setCodigoTocado] = useState(equipo !== null);
  const [error, setError] = useState<string | null>(null);

  const m = useMutation({
    mutationFn: async () => {
      const r = armarEquipo(f, equipo?.id);
      if (!r.ok) throw new Error(r.error);
      return guardarEquipo(r.datos);
    },
    onSuccess: () => {
      void cliente.invalidateQueries({ queryKey: ['equipos'] });
      void cliente.invalidateQueries({ queryKey: ['catalogo-tarifas'] });
      cerrar();
    },
    onError: (e) => setError(e instanceof Error ? e.message : 'No se pudo guardar.'),
  });

  const poner = (campo: keyof FormEquipo, valor: string) => {
    setError(null);
    setF((v) => ({ ...v, [campo]: valor }));
  };
  const ponerTipo = (codigo: string) => {
    const t = tipos.data?.find((x) => x.codigo === codigo);
    setError(null);
    setF((v) => ({
      ...v,
      tipo: codigo,
      unidad: t?.unidad ?? v.unidad,
      ...(codigoTocado || !t ? {} : { codigo: proponerCodigo(t.prefijo, codigos) }),
    }));
  };
  const obrasAbiertas = (obras.data ?? []).filter((o) => o.activa || o.id === f.obra_id);
  const campo = (c: keyof FormEquipo, etiqueta: string, extra?: { placeholder?: string; mono?: boolean }) => (
    <label className="text-sm">
      {etiqueta}
      <input
        className={`${entrada} ${extra?.mono ? 'font-mono' : ''}`}
        placeholder={extra?.placeholder}
        value={f[c] as string}
        onChange={(e) => poner(c, e.target.value)}
      />
    </label>
  );

  return (
    <section className="rounded-lg bg-white p-5 shadow-sm">
      <h2 className="text-base font-semibold">{equipo ? `Editar ${equipo.codigo}` : 'Nuevo equipo'}</h2>
      <div className="mt-3 grid gap-3 sm:grid-cols-3">
        <label className="text-sm">
          Tipo
          <select className={entrada} value={f.tipo} onChange={(e) => ponerTipo(e.target.value)}>
            <option value="">Escoja el tipo</option>
            {(tipos.data ?? []).map((t) => (
              <option key={t.codigo} value={t.codigo}>
                {t.nombre}
                {t.clase === 'menor' ? ' (menor)' : ''}
              </option>
            ))}
          </select>
        </label>
        <label className="text-sm">
          Código
          <input
            className={`${entrada} font-mono`}
            value={f.codigo}
            placeholder="EXC-01"
            onChange={(e) => {
              setCodigoTocado(true);
              poner('codigo', e.target.value.toUpperCase());
            }}
          />
        </label>
        <label className="text-sm">
          Se mide en
          <select className={entrada} value={f.unidad} onChange={(e) => poner('unidad', e.target.value as Unidad)}>
            {(Object.keys(ETIQUETA_UNIDAD) as Unidad[]).map((u) => (
              <option key={u} value={u}>
                {ETIQUETA_UNIDAD[u]}
              </option>
            ))}
          </select>
        </label>
        {campo('marca', 'Marca')}
        {campo('linea', 'Línea o modelo')}
        {campo('placa', 'Placa o registro MC', { mono: true })}
        {campo('modelo_anio', 'Año del modelo')}
        {campo('motor', 'N.º de motor', { mono: true })}
        {campo('serie', 'N.º de serie o chasis', { mono: true })}
        {campo('lectura_base', f.unidad === 'km' ? 'Kilometraje al recibirla' : 'Horómetro al recibirla', {
          placeholder: f.unidad === 'ninguna' ? 'No aplica' : '',
        })}
        <label className="text-sm">
          Estado
          <select className={entrada} value={f.estado_manual} onChange={(e) => poner('estado_manual', e.target.value)}>
            {ESTADOS_MANUALES.map((s) => (
              <option key={s.valor} value={s.valor}>
                {s.etiqueta}
              </option>
            ))}
          </select>
        </label>
        <label className="text-sm">
          Obra donde está
          <select className={entrada} value={f.obra_id} onChange={(e) => poner('obra_id', e.target.value)}>
            <option value="">Sin obra fija (anda por varias obras)</option>
            {obrasAbiertas.map((o) => (
              <option key={o.id} value={o.id}>
                {o.nombre}
              </option>
            ))}
          </select>
        </label>
        {campo('tarifa_hora', 'Valor hora que cobra H&N', { placeholder: 'Sin tarifa' })}
        <label className="text-sm sm:col-span-2">
          Notas
          <input className={entrada} value={f.notas as string} onChange={(e) => poner('notas', e.target.value)} />
        </label>
      </div>
      <p className="mt-2 text-xs text-slate-500">
        Mover la máquina de obra también mueve a su operador. El estado Operativo se vuelve No apto o Restringido solo,
        según el preoperacional.
      </p>
      <div className="mt-4 flex justify-end gap-2">
        <button type="button" className={botonSecundario} onClick={cerrar}>
          Cancelar
        </button>
        <button type="button" className={botonPrincipal} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : equipo ? 'Guardar' : 'Crear'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </section>
  );
}

const fechaHora = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'America/Bogota' });

/** HU-06: elegir el operador o conductor de la máquina, desde una fecha. */
function CambiarOperador({ e, personas, cerrar }: { e: Equipo; personas: PersonaCampo[]; cerrar: () => void }) {
  const cliente = useQueryClient();
  const hoy = hoyColombia();
  const [perfil, setPerfil] = useState(e.operadorId ?? '');
  const [fecha, setFecha] = useState(hoy);
  const [error, setError] = useState<string | null>(null);
  const persona = personas.find((p) => p.id === perfil) ?? null;
  const sinCambio = (perfil || null) === e.operadorId;
  const m = useMutation({
    mutationFn: () => cambiarOperador(e.id, perfil || null, desdeCambio(fecha, hoy)),
    onSuccess: () => (void cliente.invalidateQueries({ queryKey: ['equipos'] }), void cliente.invalidateQueries({ queryKey: ['historial', e.id] }), cerrar()),
    onError: (x) => setError(x instanceof Error ? x.message : 'No se pudo hacer el cambio.'),
  });
  return (
    <div>
      <div className="flex flex-wrap items-end gap-3">
        <label className="text-sm">
          {e.vehiculo ? 'Conductor' : 'Operador'}
          <select className={`${entrada} w-72`} value={perfil} onChange={(x) => (setError(null), setPerfil(x.target.value))}>
            <option value="">Sin operador</option>
            {personas.filter((p) => puedeManejar(e, p) || p.id === e.operadorId).map((p) => (
              <option key={p.id} value={p.id}>
                {p.nombre}
                {p.rol === 'mecanico' ? ' (mecánico)' : ''}
                {p.maquina && p.maquina !== e.codigo ? ` · maneja ${p.maquina}` : ''}
              </option>
            ))}
          </select>
        </label>
        <label className="text-sm">
          Desde
          <input type="date" className={`${entrada} w-40`} max={hoy} value={fecha} onChange={(x) => x.target.value && (setError(null), setFecha(x.target.value))} />
        </label>
        <p className="flex-1 pb-1 text-sm text-slate-600">{sinCambio ? 'Elija otra persona o Sin operador.' : avisoCambio(e, persona)}</p>
        <button type="button" className={botonSecundario} onClick={cerrar}>
          Cancelar
        </button>
        <button type="button" className={botonPrincipal} disabled={sinCambio || m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : 'Guardar'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </div>
  );
}

const fechaCorta = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'America/Bogota' });

/** HU-06: obras en que estuvo la máquina y quién la manejó. */
function HistorialObras({ e }: { e: Equipo }) {
  const h = useQuery({ queryKey: ['historial', e.id], queryFn: () => traerHistorial(e.id) });
  if (h.isPending) return <p className="text-sm text-slate-500">Cargando…</p>;
  if (h.isError) return <p className="text-sm text-red-600">{h.error.message}</p>;
  if (h.data.length === 0) return <p className="text-sm text-slate-500">{e.codigo} todavía no ha estado en ninguna obra.</p>;
  return (
    <table className="w-full text-sm">
      <thead className="text-left text-xs text-slate-500">
        <tr>
          <th className="py-1 pr-3 font-medium">Cambio</th>
          <th className="py-1 pr-3 font-medium">Obra u operador</th>
          <th className="py-1 pr-3 font-medium">Desde</th>
          <th className="py-1 pr-3 font-medium">Hasta</th>
          <th className="py-1 pr-3 font-medium">Lo hizo</th>
        </tr>
      </thead>
      <tbody>
        {h.data.map((x, i) => (
          <tr key={i}>
            <td className="py-1 pr-3">{x.tipo === 'obra' ? 'Obra' : 'Operador'}</td>
            <td className="py-1 pr-3">{x.detalle}</td>
            <td className="py-1 pr-3">{fechaHora.format(new Date(x.desde))}</td>
            <td className="py-1 pr-3">{x.hasta ? fechaHora.format(new Date(x.hasta)) : 'Hoy'}</td>
            <td className="py-1 pr-3">{x.hechoPor ?? '—'}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

/** HU-28: cada novedad del preoperacional hasta su orden de trabajo (base de la hoja de vida). */
function HistorialNovedades({ e }: { e: Equipo }) {
  const n = useQuery({ queryKey: ['novedades-equipo', e.id], queryFn: () => traerNovedadesEquipo(e.id) });
  if (n.isPending) return <p className="text-sm text-slate-500">Cargando…</p>;
  if (n.isError) return <p className="text-sm text-red-600">{n.error.message}</p>;
  if (n.data.length === 0) return <p className="text-sm text-slate-500">{e.codigo} no ha tenido novedades en el preoperacional.</p>;
  return (
    <table className="w-full text-sm">
      <thead className="text-left text-xs text-slate-500">
        <tr>
          <th className="py-1 pr-3 font-medium">Ítem</th>
          <th className="py-1 pr-3 font-medium">Tipo</th>
          <th className="py-1 pr-3 font-medium">Abierta</th>
          <th className="py-1 pr-3 text-right font-medium">Días</th>
          <th className="py-1 pr-3 font-medium">Orden de trabajo</th>
          <th className="py-1 pr-3 font-medium">Mecánico</th>
          <th className="py-1 pr-3 font-medium">Corregida</th>
        </tr>
      </thead>
      <tbody>
        {n.data.map((x, i) => (
          <tr key={i}>
            <td className="py-1 pr-3">
              {x.item}
              {x.vecesReportada > 1 && <span className="block text-xs text-slate-500">Reportada {x.vecesReportada} veces</span>}
            </td>
            <td className="py-1 pr-3">{x.critico ? 'Crítica (NO APTO)' : 'No crítica (RESTR.)'}</td>
            <td className="py-1 pr-3">{fechaCorta.format(new Date(x.abiertaEn))}</td>
            <td className="py-1 pr-3 text-right tabular-nums">{diasAbierta(x)}</td>
            <td className="py-1 pr-3">{x.ordenTrabajo ?? '—'}</td>
            <td className="py-1 pr-3">{x.mecanico ?? '—'}</td>
            <td className="py-1 pr-3">
              {x.abierta ? <span className="rounded bg-amber-100 px-2 py-0.5 text-xs text-amber-800">Abierta</span> : x.corregidaEn ? fechaCorta.format(new Date(x.corregidaEn)) : '—'}
            </td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

function Historial({ e }: { e: Equipo }) {
  return (
    <div className="space-y-4">
      <div>
        <p className="mb-1 text-sm font-medium">Obras y operadores</p>
        <HistorialObras e={e} />
      </div>
      <div>
        <p className="mb-1 text-sm font-medium">Novedades del preoperacional</p>
        <HistorialNovedades e={e} />
      </div>
    </div>
  );
}

type Panel = 'operador' | 'historial' | 'activo' | null;

function FilaEquipo({ e, personas, editar, verDeUna }: { e: Equipo; personas: PersonaCampo[]; editar: () => void; verDeUna: boolean }) {
  const cliente = useQueryClient();
  const [abierto, setAbierto] = useState<Panel>(verDeUna ? 'historial' : null);
  const [error, setError] = useState<string | null>(null);
  const acceso = useMutation({
    mutationFn: () => cambiarActivo(e, !e.activo),
    onSuccess: () => (setAbierto(null), void cliente.invalidateQueries({ queryKey: ['equipos'] })),
    onError: (x) => setError(x instanceof Error ? x.message : 'No se pudo hacer el cambio.'),
  });
  const estado = ESTADOS_EQUIPO[e.estado];
  const alternar = (p: Panel) => (setError(null), setAbierto(abierto === p ? null : p));

  return (
    <>
      <FilaClic
        abierta={abierto !== null}
        alAbrir={abierto === 'operador' ? undefined : () => (setError(null), setAbierto(abierto ? null : 'historial'))}
        className={`border-b ${e.activo ? '' : 'text-slate-400'}`}
      >
        <td id={`ver-${e.id}`} className="py-2 pr-3 pl-3 font-mono font-medium">{e.codigo}</td>
        <td className="py-2 pr-3">
          {e.tipoNombre}
          <span className="block text-xs text-slate-500">{[e.marca, e.linea].filter(Boolean).join(' ')}</span>
        </td>
        <td className="py-2 pr-3 font-mono">{e.placa ?? '—'}</td>
        <td className="py-2 pr-3">
          {e.activo ? (e.obra ?? 'Sin obra fija') : '—'}
          <span className="block text-xs text-slate-500">{e.activo ? (e.operador ?? 'Sin operador') : ''}</span>
        </td>
        <td className="py-2 pr-3">
          {e.activo ? (
            estado && <span className={`rounded px-2 py-0.5 text-xs ${estado.clase}`}>{estado.etiqueta}</span>
          ) : (
            'Desactivado'
          )}
        </td>
        <td className="py-2 pr-3 text-right">{e.tarifa !== null ? `$${pesos.format(e.tarifa)}` : '—'}</td>
        <td className="py-2">
          <div className="flex justify-end gap-1">
            <button type="button" className={`${botonSecundario} w-20`} disabled={!e.activo} onClick={editar}>
              Editar
            </button>
            <button
              type="button"
              className={`${botonSecundario} w-24`}
              disabled={!e.activo}
              onClick={() => alternar('operador')}
            >
              Operador
            </button>
            <button type="button" className={`${botonSecundario} w-24`} onClick={() => alternar('historial')}>
              Historial
            </button>
            <button type="button" className={`${botonSecundario} w-28`} onClick={() => alternar('activo')}>
              {e.activo ? 'Desactivar' : 'Activar'}
            </button>
          </div>
        </td>
      </FilaClic>
      {abierto === 'operador' && (
        <tr className="border-b bg-slate-50">
          <td colSpan={7} className="p-3">
            <CambiarOperador e={e} personas={personas} cerrar={() => setAbierto(null)} />
          </td>
        </tr>
      )}
      {abierto === 'historial' && (
        <tr className="border-b bg-slate-50">
          <td colSpan={7} className="p-3">
            <Historial e={e} />
          </td>
        </tr>
      )}
      {abierto === 'activo' && (
        <tr className="border-b bg-slate-50">
          <td colSpan={7} className="p-3">
            <div className="flex items-center gap-2">
              <p className="text-sm">
                {e.activo
                  ? `${e.codigo} sale de su obra${e.operador ? ` y ${e.operador} queda sin máquina` : ''}. No sale en el celular. Lo reportado no se borra.`
                  : `${e.codigo} vuelve a la lista. Ubíquelo en una obra y asígnele operador.`}
              </p>
              <button type="button" className={`${botonPrincipal} ml-auto`} disabled={acceso.isPending} onClick={() => acceso.mutate()}>
                {acceso.isPending ? 'Guardando' : e.activo ? 'Desactivar' : 'Activar'}
              </button>
            </div>
            {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
          </td>
        </tr>
      )}
    </>
  );
}

/** HU-05 y HU-06: la administradora crea y edita equipos, los ubica en obras y les asigna operador. */
export function EquiposPage() {
  const equipos = useQuery({ queryKey: ['equipos'], queryFn: traerEquipos });
  const tipos = useQuery({ queryKey: ['tipos-equipo'], queryFn: traerTipos });
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const [texto, setTexto] = useState('');
  // Desde Hoy se llega con ?ver=<id>: ese equipo sale con su historial abierto.
  const [params] = useSearchParams();
  const ver = params.get('ver');
  useEffect(() => {
    if (ver && equipos.isSuccess) document.getElementById(`ver-${ver}`)?.scrollIntoView({ block: 'center' });
  }, [ver, equipos.isSuccess]);
  const [tipo, setTipo] = useState('');
  const [obra, setObra] = useState('');
  const [verInactivos, setVerInactivos] = useState(false);
  const [ficha, setFicha] = useState<{ equipo: Equipo | null } | null>(null);
  const personas = useQuery({
    queryKey: ['personas-campo', equipos.dataUpdatedAt],
    queryFn: () => traerPersonasCampo(equipos.data ?? []),
    enabled: equipos.isSuccess,
  });

  const lista = equipos.data ? filtrarEquipos(equipos.data, { texto, tipo, obra, verInactivos }) : [];
  const codigos = (equipos.data ?? []).map((e) => e.codigo);

  return (
    <main className="mx-auto max-w-6xl space-y-4 p-6">
      {ficha && <FichaEquipo key={ficha.equipo?.id ?? 'nuevo'} equipo={ficha.equipo} codigos={codigos} cerrar={() => setFicha(null)} />}
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex flex-wrap items-end gap-3">
          <div className="flex flex-1 flex-wrap items-end gap-3">
            <label className="text-sm">
              Buscar
              <input className={`${entrada} w-64`} placeholder="Código, placa, marca, serie u operador" value={texto} onChange={(e) => setTexto(e.target.value)} />
            </label>
            <label className="text-sm">
              Tipo
              <select className={entrada} value={tipo} onChange={(e) => setTipo(e.target.value)}>
                <option value="">Todos</option>
                {(tipos.data ?? []).map((t) => (
                  <option key={t.codigo} value={t.codigo}>
                    {t.nombre}
                  </option>
                ))}
              </select>
            </label>
            <label className="text-sm">
              Obra
              <select className={entrada} value={obra} onChange={(e) => setObra(e.target.value)}>
                <option value="">Todas</option>
                <option value="sin">Sin obra fija</option>
                {(obras.data ?? []).map((o) => (
                  <option key={o.id} value={o.id}>
                    {o.nombre}
                  </option>
                ))}
              </select>
            </label>
            <label className="flex items-center gap-2 pb-1 text-sm">
              <input type="checkbox" checked={verInactivos} onChange={(e) => setVerInactivos(e.target.checked)} />
              Ver desactivados
            </label>
          </div>
          <div className="shrink-0">
            <button type="button" className={`${botonPrincipal} w-36`} disabled={ficha !== null} onClick={() => setFicha({ equipo: null })}>
              Nuevo equipo
            </button>
          </div>
        </div>

        {equipos.isPending ? (
          <p className="mt-4 text-sm text-slate-500">Cargando…</p>
        ) : equipos.isError ? (
          <p className="mt-4 text-sm text-red-600">No se pudieron cargar los equipos. Revise la conexión.</p>
        ) : (
          <table className="mt-4 w-full text-sm">
            <thead className="border-b text-left text-xs text-slate-500">
              <tr>
                <th className="py-2 pr-3 pl-3 font-medium">Código</th>
                <th className="py-2 pr-3 font-medium">Tipo</th>
                <th className="py-2 pr-3 font-medium">Placa</th>
                <th className="py-2 pr-3 font-medium">Obra · operador</th>
                <th className="py-2 pr-3 font-medium">Estado</th>
                <th className="py-2 pr-3 text-right font-medium">Valor hora</th>
                <th className="py-2" />
              </tr>
            </thead>
            <tbody>
              {lista.map((e) => (
                <FilaEquipo key={e.id} e={e} verDeUna={e.id === ver} personas={personas.data ?? []} editar={() => setFicha({ equipo: e })} />
              ))}
            </tbody>
          </table>
        )}
        {equipos.data && lista.length === 0 && <p className="mt-4 text-sm text-slate-500">Ningún equipo coincide con la búsqueda.</p>}
        <p className="mt-4 text-xs text-slate-500">
          {lista.length} de {equipos.data?.filter((e) => e.activo).length ?? 0} equipos activos. Al mover una máquina de obra,
          su operador se va con ella. Cada persona maneja una sola máquina: al darle otra, la anterior queda sin operador.
        </p>
      </section>
    </main>
  );
}
