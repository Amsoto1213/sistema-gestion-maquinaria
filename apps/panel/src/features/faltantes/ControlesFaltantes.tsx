import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';
import { Lista } from '../marco/Lista';
import { FilaClic } from '../marco/Fila';
import type { Opcion } from '../reportes/consulta';
import { fechaCorta } from '../reportes/formato';
import {
  armarControl, crearControl, DIAS_ATRAS, hoyColombia, textoLecturas, textoTrabajado, traerContexto, traerFaltantes, traerListas,
  type FormControl,
} from './faltantes';

const entrada = 'mt-1 block w-full rounded-md border border-slate-300 bg-white px-2 py-1.5 text-sm';
const secundario = 'w-36 shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';

/**
 * TEMPORAL (22-dic): mientras los operadores se adaptan, la administradora hace
 * los controles diarios que faltan. Se apaga con el parámetro controles_admin.
 */
export function ControlesFaltantes() {
  const [abierto, setAbierto] = useState(false);
  const [form, setForm] = useState<{ fecha: string; equipo: string } | null>(null);
  const [hecho, setHecho] = useState<string | null>(null);
  const faltantes = useQuery({ queryKey: ['reportes', 'faltantes'], queryFn: traerFaltantes });
  if (faltantes.isError) return <p className="mb-4 text-sm text-red-600">{faltantes.error.message}</p>;
  const lista = faltantes.data;
  if (!lista) return null;

  const abrir = (fecha: string, equipo: string) => {
    setHecho(null);
    setForm({ fecha, equipo });
  };
  return (
    <section className="mb-4 rounded-lg border border-slate-300 bg-white p-4 shadow-sm">
      <div className="flex items-center gap-3">
        <p className="flex-1 font-medium">
          {lista.length === 0
            ? `No faltan controles diarios en los últimos ${DIAS_ATRAS} días`
            : lista.length === 1
              ? `Falta 1 control diario en los últimos ${DIAS_ATRAS} días`
              : `Faltan ${lista.length} controles diarios en los últimos ${DIAS_ATRAS} días`}
        </p>
        <button type="button" className={secundario} disabled={lista.length === 0} onClick={() => setAbierto((v) => !v)}>
          {abierto && lista.length > 0 ? 'Ocultar' : 'Ver cuáles'}
        </button>
        <button type="button" className={secundario} onClick={() => abrir('', '')}>Agregar control</button>
      </div>
      {hecho && <p className="mt-2 text-sm text-emerald-700">{hecho}</p>}
      {form && (
        <Formulario
          key={`${form.fecha}|${form.equipo}`}
          inicial={form}
          onCerrar={() => setForm(null)}
          onHecho={(texto) => {
            setForm(null);
            setHecho(texto);
          }}
        />
      )}
      {abierto && lista.length > 0 && (
        <div className="mt-3 max-h-80 overflow-y-auto">
          <table className="w-full text-left text-sm">
            <thead className="text-slate-600">
              <tr>
                {['Fecha', 'Máquina', 'Operador', ''].map((t) => <th key={t} className="px-2 py-1 font-medium">{t}</th>)}
              </tr>
            </thead>
            <tbody>
              {lista.map((f) => (
                <FilaClic
                  key={`${f.fecha}|${f.equipo_id}`}
                  abierta={form?.fecha === f.fecha && form.equipo === f.equipo_id}
                  // Con un control a medio llenar, un clic en otra fila no lo borra.
                  alAbrir={form ? undefined : () => abrir(f.fecha, f.equipo_id)}
                  className="border-t border-slate-200"
                >
                  <td className="px-2 py-1 whitespace-nowrap">{fechaCorta(f.fecha)}</td>
                  <td className="px-2 py-1 font-mono">{f.equipo}</td>
                  <td className="px-2 py-1">{f.operador}</td>
                  <td className="px-2 py-1 text-right">
                    <button
                      type="button"
                      className="text-indigo-700 hover:underline"
                      aria-label={`Hacer el control de ${f.equipo} del ${fechaCorta(f.fecha)}`}
                      onClick={() => abrir(f.fecha, f.equipo_id)}
                    >
                      Hacer
                    </button>
                  </td>
                </FilaClic>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

function Formulario({ inicial, onCerrar, onHecho }: { inicial: { fecha: string; equipo: string }; onCerrar: () => void; onHecho: (t: string) => void }) {
  const cliente = useQueryClient();
  // El mismo id en cada intento: si la red falla y repite, no se duplica.
  const [clientId] = useState(() => crypto.randomUUID());
  const [f, setF] = useState<FormControl>({
    ...inicial, operador: '', obra: '', lectura: '', standby: 'no', actividad: '', recibo: '', observaciones: '',
  });
  // Operador y obra salen de quién tenía la máquina ese día, hasta que ella los cambie.
  const [tocado, setTocado] = useState<{ operador?: true; obra?: true }>({});
  const listas = useQuery({ queryKey: ['listas-control'], queryFn: traerListas, staleTime: 5 * 60_000 });
  const contexto = useQuery({
    queryKey: ['reportes', 'contexto-control', f.equipo, f.fecha],
    queryFn: () => traerContexto(f.equipo, f.fecha),
    enabled: f.equipo !== '' && f.fecha !== '',
  });
  const c = contexto.data;
  const valores: FormControl = {
    ...f,
    operador: tocado.operador ? f.operador : (c?.operador_id ?? ''),
    obra: tocado.obra ? f.obra : (c?.obra_id ?? ''),
  };
  const m = useMutation({
    mutationFn: async () => {
      const r = armarControl(valores, clientId);
      if (!r.ok) throw new Error(r.error);
      await crearControl(r.p);
    },
    onSuccess: () => {
      void cliente.invalidateQueries({ queryKey: ['reportes'] });
      onHecho(`Control del ${fechaCorta(valores.fecha)} guardado.`);
    },
  });
  const poner = (cambio: Partial<FormControl>) => {
    m.reset();
    setF((x) => ({ ...x, ...cambio }));
  };
  const lista = (campo: 'equipo' | 'operador' | 'obra' | 'actividad', opciones: Opcion[] | undefined, vacio: string) => (
    <Lista
      className={entrada}
      disabled={!opciones}
      value={valores[campo]}
      onChange={(e) => {
        poner({ [campo]: e.target.value });
        // Otra máquina: se vuelve a proponer quién la tenía.
        if (campo === 'equipo') setTocado({});
        else if (campo !== 'actividad') setTocado((t) => ({ ...t, [campo]: true }));
      }}
    >
      <option value="">{vacio}</option>
      {opciones?.map((o) => <option key={o.id} value={o.id}>{o.etiqueta}</option>)}
    </Lista>
  );
  const nota = contexto.isError ? contexto.error.message : c ? (textoTrabajado(f.lectura, c) ?? textoLecturas(c)) : ' ';

  return (
    <form
      className="mt-3 rounded-md border border-slate-300 bg-slate-50 p-3"
      onSubmit={(e) => {
        e.preventDefault();
        if (!m.isPending) m.mutate();
      }}
    >
      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        <Campo etiqueta="Fecha">
          <input type="date" className={entrada} max={hoyColombia()} value={f.fecha} onChange={(e) => (poner({ fecha: e.target.value }), setTocado({}))} />
        </Campo>
        <Campo etiqueta="Máquina">{lista('equipo', listas.data?.equipos, 'Escoja')}</Campo>
        <Campo etiqueta="Operador">{lista('operador', listas.data?.operadores, 'Escoja')}</Campo>
        <Campo etiqueta="Obra">{lista('obra', listas.data?.obras, 'Sin obra')}</Campo>
        <Campo etiqueta="Lectura final" nota={nota}>
          <input className={entrada} inputMode="decimal" value={f.lectura} onChange={(e) => poner({ lectura: e.target.value })} />
        </Campo>
        <Campo etiqueta="Hubo standby">
          <Lista className={entrada} value={f.standby} onChange={(e) => poner({ standby: e.target.value as 'si' | 'no' })}>
            <option value="no">No</option>
            <option value="si">Sí</option>
          </Lista>
        </Campo>
        <Campo etiqueta="Actividad (opcional)">{lista('actividad', listas.data?.actividades, 'Sin decir')}</Campo>
        <Campo etiqueta="Recibo N.º (opcional)">
          <input className={entrada} value={f.recibo} onChange={(e) => poner({ recibo: e.target.value })} />
        </Campo>
      </div>
      <div className="mt-3 flex items-end gap-2">
        <div className="flex-1">
          <Campo etiqueta="Observaciones (opcional)">
            <input className={entrada} value={f.observaciones} onChange={(e) => poner({ observaciones: e.target.value })} />
          </Campo>
        </div>
        <button type="button" className={secundario} onClick={onCerrar}>Cancelar</button>
        <button type="submit" disabled={m.isPending} className="w-40 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40">
          {m.isPending ? 'Guardando…' : 'Guardar control'}
        </button>
      </div>
      {m.isError && <p className="mt-2 text-right text-sm text-red-600">{m.error.message}</p>}
      {listas.isError && <p className="mt-2 text-sm text-red-600">No se pudieron cargar las listas.</p>}
      <p className="mt-2 text-xs text-slate-500">
        Queda como hecho por la administradora y sin firmas. El operario y la obra pueden firmarlo aquí, al abrir el control.
      </p>
    </form>
  );
}

function Campo({ etiqueta, nota, children }: { etiqueta: string; nota?: string; children: ReactNode }) {
  return (
    <label className="block text-sm">
      {etiqueta}
      {children}
      {nota && <span className="mt-0.5 block text-xs text-slate-500">{nota}</span>}
    </label>
  );
}
