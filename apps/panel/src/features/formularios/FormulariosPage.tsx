import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { Lista } from '../marco/Lista';
import { traerCatalogos } from '../reportes/consulta';
import { FilaClic } from '../marco/Fila';
import {
  CAMPO_NUEVO,
  consultaCampos,
  datosDeCampo,
  FORMULARIOS,
  guardarCampo,
  mover,
  ordenarCampos,
  TIPOS_ITEM,
  traerTiposEquipo,
  type Campo,
  type DatosCampo,
  type Formulario,
} from './formularios';

const entrada = 'w-full rounded-md border border-slate-300 px-2 py-1 text-sm disabled:opacity-40';
const botonSecundario =
  'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';
const boton = 'w-28 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';

const consultaCatalogos = { queryKey: ['catalogos'], queryFn: traerCatalogos, staleTime: 5 * 60_000 };

/** El mismo formulario para crear y para editar un ítem. */
function FormItem({ formulario, campo, cerrar }: { formulario: Formulario; campo: Campo | null; cerrar: () => void }) {
  const cliente = useQueryClient();
  const tipos = useQuery({ queryKey: ['tipos-equipo'], queryFn: traerTiposEquipo, staleTime: 5 * 60_000 });
  const catalogos = useQuery(consultaCatalogos);
  const maquinas = catalogos.data?.equipos ?? [];
  const [d, setD] = useState<DatosCampo>(() => (campo ? datosDeCampo(campo) : CAMPO_NUEVO));
  const [error, setError] = useState<string | null>(null);
  const m = useMutation({
    mutationFn: () => guardarCampo({ ...d, formulario, ...(campo ? { id: campo.id } : {}) }),
    onSuccess: () => (void cliente.invalidateQueries({ queryKey: consultaCampos.queryKey }), cerrar()),
    onError: (e) => setError(e.message),
  });
  const poner = (cambio: Partial<DatosCampo>) => (setError(null), setD({ ...d, ...cambio }));
  return (
    <div className="rounded-md border border-slate-300 bg-slate-50 p-3">
      <div className="grid gap-3 sm:grid-cols-2">
        <label className="text-sm">
          Nombre del ítem
          <input
            className={entrada}
            placeholder="Por ejemplo: Tramo, Bomba, Horas extra"
            value={d.etiqueta}
            onChange={(e) => poner({ etiqueta: e.target.value })}
          />
        </label>
        <label className="text-sm">
          Cómo se responde
          <Lista className={entrada} disabled={campo !== null} value={d.tipo} onChange={(e) => poner({ tipo: e.target.value })}>
            {Object.entries(TIPOS_ITEM).map(([v, t]) => (
              <option key={v} value={v}>{t}</option>
            ))}
          </Lista>
        </label>
        <label className="text-sm">
          Quién lo llena
          <Lista className={entrada} value={d.llena} onChange={(e) => poner({ llena: e.target.value })}>
            <option value="celular">La persona de campo, en el celular</option>
            <option value="panel">La administradora, en el panel</option>
          </Lista>
        </label>
        <label className="flex items-end gap-2 pb-1 text-sm">
          <input type="checkbox" checked={d.obligatorio} onChange={(e) => poner({ obligatorio: e.target.checked })} />
          Obligatorio (si falta, el reporte llega igual y dice “sin responder”)
        </label>
        {d.tipo === 'lista' && (
          <label className="text-sm sm:col-span-2">
            Opciones, una por renglón
            <textarea className={entrada} rows={4} value={d.opciones} onChange={(e) => poner({ opciones: e.target.value })} />
          </label>
        )}
        <fieldset className="text-sm sm:col-span-2">
          <legend>Para qué tipos de máquina (sin tipos ni máquinas, sale en todas)</legend>
          {tipos.isError && <p className="text-red-600">{tipos.error.message}</p>}
          <div className="mt-1 grid grid-cols-2 gap-x-3 gap-y-1 md:grid-cols-4">
            {(tipos.data ?? []).map((t) => (
              <label key={t.codigo} className="flex items-center gap-2">
                <input
                  type="checkbox"
                  checked={d.tiposEquipo.includes(t.codigo)}
                  onChange={(e) =>
                    poner({
                      tiposEquipo: e.target.checked
                        ? [...d.tiposEquipo, t.codigo]
                        : d.tiposEquipo.filter((x) => x !== t.codigo),
                    })
                  }
                />
                {t.nombre}
              </label>
            ))}
          </div>
        </fieldset>
        <div className="text-sm sm:col-span-2">
          <label>
            Para máquinas específicas
            <Lista
              className={`${entrada} block sm:w-80`}
              value=""
              onChange={(e) => e.target.value && poner({ equipos: [...d.equipos, e.target.value] })}
            >
              <option value="">Agregar una máquina…</option>
              {maquinas.filter((x) => !d.equipos.includes(x.id)).map((x) => (
                <option key={x.id} value={x.id}>{x.etiqueta}</option>
              ))}
            </Lista>
          </label>
          {catalogos.isError && <p className="text-red-600">No se pudieron cargar las máquinas. Revise la conexión.</p>}
          {d.equipos.length > 0 && (
            <ul className="mt-2 flex flex-wrap gap-2">
              {d.equipos.map((id) => {
                const nombre = maquinas.find((x) => x.id === id)?.etiqueta ?? 'Máquina';
                return (
                  <li key={id} className="flex items-center gap-2 rounded-md border border-slate-300 bg-white px-2 py-1">
                    {nombre}
                    <button
                      type="button"
                      aria-label={`Quitar ${nombre}`}
                      className="text-xs text-red-600 hover:underline"
                      onClick={() => poner({ equipos: d.equipos.filter((x) => x !== id) })}
                    >
                      Quitar
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      </div>
      <div className="mt-3 flex justify-end gap-2">
        <button type="button" className={botonSecundario} onClick={cerrar}>
          Cancelar
        </button>
        <button type="button" className={boton} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : campo ? 'Guardar' : 'Crear'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </div>
  );
}

/** Quitar del formulario o volver a poner. Nunca borra respuestas. */
function QuitarItem({ campo, cerrar }: { campo: Campo; cerrar: () => void }) {
  const cliente = useQueryClient();
  const m = useMutation({
    mutationFn: () =>
      guardarCampo({ ...datosDeCampo(campo), formulario: campo.formulario, id: campo.id, activo: !campo.activo }),
    onSuccess: () => (void cliente.invalidateQueries({ queryKey: consultaCampos.queryKey }), cerrar()),
  });
  return (
    <div className="rounded-md border border-slate-300 bg-slate-50 p-3">
      <div className="flex items-center gap-2">
        <p className="text-sm">
          {campo.activo
            ? `${campo.etiqueta} deja de salir en el formulario. Lo que ya respondieron se conserva en los reportes y en el Excel.`
            : `${campo.etiqueta} vuelve a salir en el formulario.`}
        </p>
        <button type="button" className={`${boton} ml-auto`} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : campo.activo ? 'Quitar' : 'Poner'}
        </button>
      </div>
      {m.isError && <p className="mt-2 text-right text-sm text-red-600">{m.error.message}</p>}
    </div>
  );
}

/** HU-33: la administradora crea, ordena y quita los ítems de cada formulario. */
export function FormulariosPage() {
  const cliente = useQueryClient();
  const campos = useQuery(consultaCampos);
  const tipos = useQuery({ queryKey: ['tipos-equipo'], queryFn: traerTiposEquipo, staleTime: 5 * 60_000 });
  const [formulario, setFormulario] = useState<Formulario>('control_diario');
  const [abierta, setAbierta] = useState<{ id: string; que: 'nuevo' | 'editar' | 'quitar' } | null>(null);
  const orden = useMutation({
    mutationFn: ordenarCampos,
    onSettled: () => cliente.invalidateQueries({ queryKey: consultaCampos.queryKey }),
  });

  const actual = FORMULARIOS.find((f) => f.valor === formulario)!;
  const suyos = (campos.data ?? []).filter((c) => c.formulario === formulario);
  const vigentes = suyos.filter((c) => c.activo);
  const quitados = suyos.filter((c) => !c.activo);
  const catalogos = useQuery(consultaCatalogos);
  const codigoMaquina = (id: string) => catalogos.data?.equipos.find((e) => e.id === id)?.etiqueta.split(' · ')[0] ?? 'Máquina';
  const nombreTipo = (codigo: string) => tipos.data?.find((t) => t.codigo === codigo)?.nombre ?? codigo;

  const fila = (c: Campo, i: number) => {
    const aqui = abierta?.id === c.id ? abierta.que : null;
    const alternar = (que: 'editar' | 'quitar') => setAbierta(aqui === que ? null : { id: c.id, que });
    const correr = (paso: 1 | -1) => {
      const ids = mover(vigentes.map((v) => v.id), i, paso);
      if (ids) orden.mutate(ids);
    };
    return (
      <Fragment key={c.id}>
        <FilaClic
          abierta={aqui !== null}
          alAbrir={aqui ? undefined : () => alternar(c.activo ? 'editar' : 'quitar')}
          className={`border-b ${c.activo ? '' : 'text-slate-400'}`}
        >
          <td className="py-2 pr-3 pl-3">
            {c.etiqueta}
            {c.tipo === 'lista' && <span className="block text-xs text-slate-500">{c.opciones.join(' · ')}</span>}
          </td>
          <td className="py-2 pr-3">{TIPOS_ITEM[c.tipo] ?? c.tipo}</td>
          <td className="py-2 pr-3">{c.obligatorio ? 'Sí' : 'No'}</td>
          <td className="py-2 pr-3">{c.llena === 'panel' ? 'Panel' : 'Celular'}</td>
          <td className="py-2 pr-3">{[...c.tipos_equipo.map(nombreTipo), ...c.equipos.map(codigoMaquina)].join(', ') || 'Todas'}</td>
          <td className="py-2">
            <div className="flex justify-end gap-1">
              {c.activo && (
                <>
                  <button type="button" aria-label={`Subir ${c.etiqueta}`} className={`${botonSecundario} w-9`} disabled={i === 0 || orden.isPending} onClick={() => correr(-1)}>
                    ↑
                  </button>
                  <button type="button" aria-label={`Bajar ${c.etiqueta}`} className={`${botonSecundario} w-9`} disabled={i === vigentes.length - 1 || orden.isPending} onClick={() => correr(1)}>
                    ↓
                  </button>
                  <button type="button" className={`${botonSecundario} w-20`} onClick={() => alternar('editar')}>
                    Editar
                  </button>
                </>
              )}
              <button type="button" className={`${botonSecundario} w-32`} onClick={() => alternar('quitar')}>
                {c.activo ? 'Quitar' : 'Volver a poner'}
              </button>
            </div>
          </td>
        </FilaClic>
        {aqui && (
          <tr className="border-b">
            <td colSpan={6} className="py-2">
              {aqui === 'editar' ? (
                <FormItem formulario={formulario} campo={c} cerrar={() => setAbierta(null)} />
              ) : (
                <QuitarItem campo={c} cerrar={() => setAbierta(null)} />
              )}
            </td>
          </tr>
        )}
      </Fragment>
    );
  };

  return (
    <main className="mx-auto max-w-5xl p-6">
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex items-start gap-3">
          <div className="flex-1">
            <h2 className="text-base font-semibold">Formularios</h2>
            <p className="mt-1 text-sm text-slate-500">
              Agregue lo que necesite saber en cada reporte. Al celular le llega la próxima vez que abra la app con señal.
            </p>
          </div>
          <button type="button" className={boton} disabled={abierta?.que === 'nuevo'} onClick={() => setAbierta({ id: '', que: 'nuevo' })}>
            Nuevo ítem
          </button>
        </div>
        <div className="mt-3 flex gap-1 border-b text-sm" role="tablist">
          {FORMULARIOS.map((f) => (
            <button
              key={f.valor}
              type="button"
              role="tab"
              aria-selected={f.valor === formulario}
              className={`rounded-md px-3 py-1 ${f.valor === formulario ? 'bg-indigo-50 font-medium text-indigo-800' : 'text-slate-600 hover:bg-slate-100'}`}
              onClick={() => (setAbierta(null), setFormulario(f.valor))}
            >
              {f.etiqueta}
            </button>
          ))}
        </div>
        <p className="mt-3 text-sm text-slate-500">Ya vienen y no se quitan: {actual.base}.</p>
        {abierta?.que === 'nuevo' && (
          <div className="mt-3">
            <FormItem key={formulario} formulario={formulario} campo={null} cerrar={() => setAbierta(null)} />
          </div>
        )}
        {campos.isPending ? (
          <p className="mt-3 text-sm text-slate-500">Cargando…</p>
        ) : campos.isError ? (
          <p className="mt-3 text-sm text-red-600">{campos.error.message}</p>
        ) : suyos.length === 0 ? (
          <p className="mt-3 text-sm text-slate-500">Todavía no ha agregado ítems a este formulario.</p>
        ) : (
          <table className="mt-3 w-full text-sm">
            <thead className="border-b text-left text-xs text-slate-500">
              <tr>
                {['Ítem', 'Respuesta', 'Obligatorio', 'Lo llena', 'Máquinas'].map((t) => (
                  <th key={t} className="py-2 pr-3 font-medium first:pl-3">{t}</th>
                ))}
                <th className="py-2" />
              </tr>
            </thead>
            <tbody>
              {vigentes.map(fila)}
              {quitados.length > 0 && (
                <tr className="border-b">
                  <td colSpan={6} className="pt-4 pb-1 text-xs text-slate-500">Quitados del formulario</td>
                </tr>
              )}
              {quitados.map(fila)}
            </tbody>
          </table>
        )}
        {orden.isError && <p className="mt-2 text-right text-sm text-red-600">{orden.error.message}</p>}
      </section>
    </main>
  );
}
