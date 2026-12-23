import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Fragment, useState } from 'react';
import { FilaClic } from '../marco/Fila';
import { datosDe, guardarObra, guardarTarifa, traerObras, traerTarifas, type DatosObra, type ObraFila } from './catalogos';

const entrada = 'w-full rounded-md border border-slate-300 px-2 py-1 text-sm';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50';
const boton = 'w-24 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';

/** Una fila con un campo y Guardar; el mensaje va debajo para no mover el botón (guía de UI §1). */
function CampoGuardable({
  inicial,
  etiqueta,
  placeholder,
  guardar,
}: {
  inicial: string;
  etiqueta: string;
  placeholder: string;
  guardar: (valor: string) => Promise<void>;
}) {
  const [valor, setValor] = useState(inicial);
  const [mensaje, setMensaje] = useState<{ ok: boolean; texto: string } | null>(null);
  const m = useMutation({
    mutationFn: () => guardar(valor),
    onSuccess: () => setMensaje({ ok: true, texto: 'Guardado.' }),
    onError: (e) => setMensaje({ ok: false, texto: e instanceof Error ? e.message : 'No se pudo guardar.' }),
  });
  return (
    <div>
      <div className="flex items-center gap-2">
        <input
          aria-label={etiqueta}
          className={entrada}
          value={valor}
          placeholder={placeholder}
          onChange={(e) => {
            setValor(e.target.value);
            setMensaje(null);
          }}
        />
        <button type="button" className={boton} disabled={m.isPending || valor === inicial} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : 'Guardar'}
        </button>
      </div>
      {mensaje && <p className={`mt-1 text-xs ${mensaje.ok ? 'text-emerald-700' : 'text-red-600'}`}>{mensaje.texto}</p>}
    </div>
  );
}

const fechaCorta = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });

/** Formulario de la obra: el mismo para crear y para editar (HU-04). */
function FormObra({ obra, cerrar }: { obra: ObraFila | null; cerrar: () => void }) {
  const cliente = useQueryClient();
  const [d, setD] = useState<DatosObra>(() =>
    obra ? datosDe(obra) : { nombre: '', direccion: '', contratista: '', responsable: '', inicio: '' },
  );
  const [error, setError] = useState<string | null>(null);
  const m = useMutation({
    mutationFn: () => guardarObra({ ...d, ...(obra ? { id: obra.id } : {}) }),
    onSuccess: () => (void cliente.invalidateQueries({ queryKey: ['catalogo-obras'] }), cerrar()),
    onError: (e) => setError(e instanceof Error ? e.message : 'No se pudo guardar.'),
  });
  const campo = (c: keyof DatosObra, etiqueta: string, placeholder = '', tipo = 'text') => (
    <label className="text-sm">
      {etiqueta}
      <input
        type={tipo}
        className={entrada}
        placeholder={placeholder}
        value={d[c]}
        onChange={(e) => (setError(null), setD({ ...d, [c]: e.target.value }))}
      />
    </label>
  );
  return (
    <div className="rounded-md border border-slate-300 bg-slate-50 p-3">
      <div className="grid gap-3 sm:grid-cols-2">
        {campo('nombre', 'Nombre de la obra')}
        {campo('direccion', 'Municipio o dirección', 'Mahates, Bolívar')}
        {campo('contratista', 'Contratista o cliente', 'UT SLG 23, Construarquing…')}
        {campo('responsable', 'Ingeniero o residente')}
        {campo('inicio', 'Fecha de inicio', '', 'date')}
      </div>
      <div className="mt-3 flex justify-end gap-2">
        <button type="button" className={botonSecundario} onClick={cerrar}>
          Cancelar
        </button>
        <button type="button" className={boton} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : obra ? 'Guardar' : 'Crear'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </div>
  );
}

/** Cerrar o reabrir. El servidor no deja cerrar una obra con máquinas o personas. */
function CerrarObra({ obra, cerrar }: { obra: ObraFila; cerrar: () => void }) {
  const cliente = useQueryClient();
  const [error, setError] = useState<string | null>(null);
  const m = useMutation({
    mutationFn: () => guardarObra({ ...datosDe(obra), id: obra.id, activa: !obra.activa }),
    onSuccess: () => (void cliente.invalidateQueries({ queryKey: ['catalogo-obras'] }), cerrar()),
    onError: (e) => setError(e instanceof Error ? e.message : 'No se pudo hacer el cambio.'),
  });
  return (
    <div className="rounded-md border border-slate-300 bg-slate-50 p-3">
      <div className="flex items-center gap-2">
        <p className="text-sm">
          {obra.activa
            ? `${obra.nombre} deja de salir para ubicar máquinas, asignar personas o dar permisos de tanqueo. Los reportes no se borran.`
            : `${obra.nombre} vuelve a recibir máquinas y personas.`}
        </p>
        <button type="button" className={`${boton} ml-auto w-28`} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Guardando' : obra.activa ? 'Cerrar obra' : 'Reabrir'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </div>
  );
}

const pesos = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 });

/**
 * HU-04: crear, editar y cerrar obras. Además, lo que pide el procedimiento
 * MTO-PRC-003 en el control diario y no llega del celular: el ingeniero o
 * residente de cada obra y el valor hora de cada máquina. Solo la administradora los ve.
 */
export function ObrasTarifasPage() {
  const cliente = useQueryClient();
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const tarifas = useQuery({ queryKey: ['catalogo-tarifas'], queryFn: traerTarifas });
  const [abierta, setAbierta] = useState<{ id: string; que: 'nueva' | 'editar' | 'cerrar' } | null>(null);

  return (
    <main className="mx-auto max-w-4xl space-y-6 p-6">
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex items-start gap-3">
          <div className="flex-1">
            <h2 className="text-base font-semibold">Obras</h2>
            <p className="mt-1 text-sm text-slate-500">
              El ingeniero y el contratista salen en el control diario y en el Excel de cada reporte de la obra.
            </p>
          </div>
          <button type="button" className={`${boton} w-32`} disabled={abierta?.que === 'nueva'} onClick={() => setAbierta({ id: '', que: 'nueva' })}>
            Nueva obra
          </button>
        </div>
        {abierta?.que === 'nueva' && (
          <div className="mt-3">
            <FormObra obra={null} cerrar={() => setAbierta(null)} />
          </div>
        )}
        {obras.isPending ? (
          <p className="mt-3 text-sm text-slate-500">Cargando…</p>
        ) : obras.isError ? (
          <p className="mt-3 text-sm text-red-600">No se pudieron cargar las obras. Revise la conexión.</p>
        ) : (
          <table className="mt-3 w-full text-sm">
            <thead className="border-b text-left text-xs text-slate-500">
              <tr>
                <th className="py-2 pr-3 pl-3 font-medium">Obra</th>
                <th className="py-2 pr-3 font-medium">Contratista</th>
                <th className="py-2 pr-3 font-medium">Ingeniero</th>
                <th className="py-2" />
              </tr>
            </thead>
            <tbody>
              {obras.data.map((o) => {
                const aqui = abierta?.id === o.id ? abierta.que : null;
                const alternar = (que: 'editar' | 'cerrar') => setAbierta(aqui === que ? null : { id: o.id, que });
                return (
                  <Fragment key={o.id}>
                    <FilaClic
                      abierta={aqui !== null}
                      alAbrir={aqui ? undefined : () => alternar('editar')}
                      className={`border-b ${o.activa ? '' : 'text-slate-400'}`}
                    >
                      <td className="py-2 pr-3 pl-3">
                        {o.nombre}
                        {!o.activa && (
                          <span className="ml-2 text-xs text-slate-400">
                            (cerrada{o.cierre ? ` el ${fechaCorta.format(new Date(o.cierre))}` : ''})
                          </span>
                        )}
                        {o.direccion && <span className="block text-xs text-slate-500">{o.direccion}</span>}
                      </td>
                      <td className="py-2 pr-3">{o.contratista ?? '—'}</td>
                      <td className="py-2 pr-3">{o.responsable ?? '—'}</td>
                      <td className="py-2">
                        <div className="flex justify-end gap-1">
                          <button type="button" className={`${botonSecundario} w-20`} onClick={() => alternar('editar')}>
                            Editar
                          </button>
                          <button type="button" className={`${botonSecundario} w-24`} onClick={() => alternar('cerrar')}>
                            {o.activa ? 'Cerrar' : 'Reabrir'}
                          </button>
                        </div>
                      </td>
                    </FilaClic>
                    {aqui && (
                      <tr className="border-b">
                        <td colSpan={4} className="py-2">
                          {aqui === 'editar' ? (
                            <FormObra obra={o} cerrar={() => setAbierta(null)} />
                          ) : (
                            <CerrarObra obra={o} cerrar={() => setAbierta(null)} />
                          )}
                        </td>
                      </tr>
                    )}
                  </Fragment>
                );
              })}
            </tbody>
          </table>
        )}
      </section>

      <section className="rounded-lg bg-white p-5 shadow-sm">
        <h2 className="text-base font-semibold">Valor hora por equipo</h2>
        <p className="mt-1 text-sm text-slate-500">
          En pesos, de la lista de maquinaria. El Excel del control diario multiplica las horas por este valor. Los
          operadores no lo ven.
        </p>
        {tarifas.isPending ? (
          <p className="mt-3 text-sm text-slate-500">Cargando…</p>
        ) : tarifas.isError ? (
          <p className="mt-3 text-sm text-red-600">No se pudieron cargar los equipos. Revise la conexión.</p>
        ) : (
          <table className="mt-3 w-full text-sm">
            <tbody>
              {tarifas.data.map((e) => {
                const actual = e.tarifa?.tarifa_hora;
                return (
                  <tr key={e.id} className="border-b last:border-0">
                    <td className="w-1/3 py-2 pr-3 align-top">
                      <span className="font-medium">{e.codigo}</span>{' '}
                      <span className="text-xs text-slate-500">{e.tipo}</span>
                    </td>
                    <td className="py-2">
                      <CampoGuardable
                        inicial={actual !== undefined && actual !== null ? pesos.format(actual) : ''}
                        etiqueta={`Valor hora de ${e.codigo}`}
                        placeholder={e.unidad === 'h' ? 'Sin tarifa' : 'Sin tarifa (va por km)'}
                        guardar={async (v) => {
                          await guardarTarifa(e.id, v);
                          void cliente.invalidateQueries({ queryKey: ['catalogo-tarifas'] });
                        }}
                      />
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        )}
      </section>
    </main>
  );
}
