import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { EvidenciasReporte } from '../evidencias/EvidenciasReporte';
import { hoyColombia } from '../faltantes/faltantes';
import { Lista } from '../marco/Lista';
import {
  armar, BODEGA, crear, notaDe, paraOtro, propuestos, textoGuardado, traerContexto, traerEncendido, traerListas, vacios, visibles,
  type CampoForm, type Tipo, type Valores,
} from './crear';

const entrada = 'mt-1 block w-full rounded-md border border-slate-300 bg-white px-2 py-1.5 text-sm';
const secundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';

type Guardado = { texto: string; otro: boolean; clientId: string; reporta: string; recibe: string };

/**
 * La administradora crea el viaje o el tanqueo que no se reportó desde el
 * celular (24-dic-2026). Apenas lo guarda, quienes estén ahí lo firman sin
 * buscarlo en la lista. Se apaga con el parámetro controles_admin.
 */
export function CrearReporte({ tipo }: { tipo: Tipo }) {
  const [abierto, setAbierto] = useState(false);
  const [hecho, setHecho] = useState<Guardado | null>(null);
  const encendido = useQuery({ queryKey: ['crear-encendido'], queryFn: traerEncendido, staleTime: 5 * 60_000 });
  if (!encendido.data) return null;
  return (
    <section className="mb-4 rounded-lg border border-slate-300 bg-white p-4 shadow-sm">
      <div className="flex items-center gap-3">
        <p className="flex-1 font-medium">¿Falta un {tipo} que no se reportó desde el celular?</p>
        <button type="button" className={`${secundario} w-36`} disabled={abierto} onClick={() => (setHecho(null), setAbierto(true))}>
          Agregar {tipo}
        </button>
      </div>
      {hecho && <p role="status" className="mt-2 text-sm text-emerald-700">{hecho.texto}</p>}
      {hecho && !hecho.otro && (
        <div className="mt-3 rounded-md border border-slate-300 bg-slate-50 p-3">
          <p className="mb-3 text-sm">Si están aquí, pueden firmarlo de una vez. Si no, firman después al abrirlo en la lista.</p>
          <EvidenciasReporte
            key={hecho.clientId}
            tabla={tipo === 'viaje' ? 'viajes_material' : 'tanqueos'}
            reporte={{ client_id: hecho.clientId, estado: 'enviado', hecho_por: { nombre: '' } }}
            rotuloReporta={tipo === 'viaje' ? 'Conductor' : 'Quien despachó'}
            reporta={hecho.reporta}
            recibe={hecho.recibe}
            soloFirmas
          />
          <div className="mt-2 flex justify-end">
            <button type="button" className={`${secundario} w-28`} onClick={() => setHecho(null)}>Cerrar</button>
          </div>
        </div>
      )}
      {abierto && (
        <Formulario
          tipo={tipo}
          alCambiar={() => setHecho(null)}
          onCerrar={() => setAbierto(false)}
          onHecho={(g) => {
            setHecho(g);
            if (!g.otro) setAbierto(false);
          }}
        />
      )}
    </section>
  );
}

function Formulario({ tipo, alCambiar, onCerrar, onHecho }: { tipo: Tipo; alCambiar: () => void; onCerrar: () => void; onHecho: (g: Guardado) => void }) {
  const cliente = useQueryClient();
  // El mismo id en cada intento: si la red falla y repite, no se duplica.
  const [clientId, setClientId] = useState(() => crypto.randomUUID());
  const [f, setF] = useState<Valores>(() => vacios(tipo));
  // Lo propuesto manda hasta que ella lo cambie.
  const [tocado, setTocado] = useState<ReadonlySet<string>>(new Set());
  const listas = useQuery({ queryKey: ['listas-crear'], queryFn: traerListas, staleTime: 5 * 60_000 });
  const contexto = useQuery({
    queryKey: ['reportes', 'contexto-oficina', f.equipo, f.fecha],
    queryFn: () => traerContexto(f.equipo, f.fecha),
    enabled: f.equipo !== '' && f.equipo !== BODEGA && f.fecha !== '',
  });
  const c = contexto.data;
  const deContexto = Object.entries(propuestos(tipo, c)).filter(([k, v]) => v !== '' && !tocado.has(k));
  const valores: Valores = { ...f, ...Object.fromEntries(deContexto) };

  const m = useMutation<void, Error, { otro: boolean }>({
    mutationFn: async () => {
      const r = armar(tipo, valores, clientId);
      if (!r.ok) throw new Error(r.error);
      await crear(tipo, r.p);
    },
    onSuccess: (_, { otro }) => {
      const reporta = listas.data?.personas.find((x) => x.id === valores.persona)?.etiqueta ?? '';
      for (const k of ['reportes', 'resumen-viajes', 'pedidos-combustible', 'tablero-hoy']) void cliente.invalidateQueries({ queryKey: [k] });
      if (otro) {
        setF(paraOtro(tipo, valores));
        setTocado(new Set(tipo === 'viaje' ? ['obra', 'persona'] : []));
        setClientId(crypto.randomUUID());
      }
      onHecho({ texto: textoGuardado(tipo, valores), otro, clientId, reporta, recibe: valores.recibe.trim() });
    },
  });
  const poner = (k: string, v: string) => {
    m.reset();
    alCambiar();
    setF((x) => ({ ...x, [k]: v }));
    // Otra máquina u otro día: se vuelve a proponer quién la tenía.
    setTocado((t) => (k === 'equipo' || k === 'fecha' ? new Set() : new Set(t).add(k)));
  };
  const guardar = (otro: boolean) => {
    if (!m.isPending) m.mutate({ otro });
  };

  return (
    <form
      className="mt-3 rounded-md border border-slate-300 bg-slate-50 p-3"
      onSubmit={(e) => {
        e.preventDefault();
        guardar(false);
      }}
    >
      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        {visibles(tipo, valores).map((x) => (
          <label key={x.k} className="block text-sm">
            {x.etiqueta}
            <Entrada campo={x} valor={valores[x.k]} listas={listas.data} poner={(v) => poner(x.k, v)} />
            <span className="mt-0.5 block min-h-4 text-xs text-slate-500">{notaDe(tipo, x.k, valores, c)}</span>
          </label>
        ))}
      </div>
      <div className="mt-2 flex items-center justify-end gap-2">
        <button type="button" className={`${secundario} w-28`} onClick={onCerrar}>Cancelar</button>
        <button type="button" className={`${secundario} w-52`} disabled={m.isPending} onClick={() => guardar(true)}>Guardar y agregar otro</button>
        <button type="submit" disabled={m.isPending} className="w-40 shrink-0 rounded-md bg-indigo-600 px-3 py-1 text-sm text-white not-disabled:hover:bg-indigo-500 disabled:opacity-40">
          {m.isPending ? 'Guardando…' : `Guardar ${tipo}`}
        </button>
      </div>
      {m.isError && <p role="alert" className="mt-2 text-right text-sm text-red-600">{m.error.message}</p>}
      {contexto.isError && <p className="mt-2 text-sm text-red-600">{contexto.error.message}</p>}
      {listas.isError && <p className="mt-2 text-sm text-red-600">No se pudieron cargar las listas.</p>}
      <p className="mt-2 text-xs text-slate-500">Queda como hecho por la administradora. Al guardarlo salen las firmas: la de quien lo hizo y la de quien recibió.</p>
    </form>
  );
}

function Entrada({ campo: x, valor, listas, poner }: { campo: CampoForm; valor: string; listas: Awaited<ReturnType<typeof traerListas>> | undefined; poner: (v: string) => void }) {
  const opciones = typeof x.opciones === 'string' ? listas?.[x.opciones] : x.opciones;
  if (x.tipo === 'lista')
    return (
      <Lista className={entrada} disabled={!opciones} value={valor} onChange={(e) => poner(e.target.value)}>
        {(x.vacio || valor === '' || typeof x.opciones === 'string') && <option value="">{x.vacio ?? 'Escoja'}</option>}
        {opciones?.map((o) => <option key={o.id} value={o.id}>{o.etiqueta}</option>)}
      </Lista>
    );
  const sugeridas = x.tipo === 'texto' && opciones ? `sugeridas-${x.k}` : undefined;
  return (
    <>
      <input
        className={entrada}
        type={x.tipo === 'fecha' ? 'date' : x.tipo === 'hora' ? 'time' : 'text'}
        max={x.tipo === 'fecha' ? hoyColombia() : undefined}
        maxLength={x.max}
        inputMode={x.tipo === 'numero' ? 'decimal' : undefined}
        list={sugeridas}
        value={valor}
        onChange={(e) => poner(e.target.value)}
      />
      {sugeridas && <datalist id={sugeridas}>{opciones?.map((o) => <option key={o.id} value={o.etiqueta} />)}</datalist>}
    </>
  );
}
