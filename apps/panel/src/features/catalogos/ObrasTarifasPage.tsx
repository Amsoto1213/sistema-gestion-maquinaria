import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { guardarContratista, guardarResponsable, guardarTarifa, traerObras, traerTarifas } from './catalogos';

const entrada = 'w-full rounded-md border border-slate-300 px-2 py-1 text-sm';
const boton = 'w-24 shrink-0 rounded-md bg-indigo-600 px-3 py-1 text-sm text-white disabled:opacity-40';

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

const pesos = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 });

/**
 * Datos que pide el procedimiento MTO-PRC-003 en el control diario y que no
 * llegan del celular: el ingeniero o residente de cada obra y el valor hora de
 * cada máquina. Solo la administradora los ve.
 */
export function ObrasTarifasPage() {
  const cliente = useQueryClient();
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const tarifas = useQuery({ queryKey: ['catalogo-tarifas'], queryFn: traerTarifas });

  return (
    <main className="mx-auto max-w-4xl space-y-6 p-6">
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <h2 className="text-base font-semibold">Obras: ingeniero y contratista</h2>
        <p className="mt-1 text-sm text-slate-500">Salen en el control diario y en el Excel de cada reporte de la obra.</p>
        {obras.isPending ? (
          <p className="mt-3 text-sm text-slate-500">Cargando…</p>
        ) : obras.isError ? (
          <p className="mt-3 text-sm text-red-600">No se pudieron cargar las obras. Revise la conexión.</p>
        ) : (
          <table className="mt-3 w-full text-sm">
            <tbody>
              {obras.data.map((o) => (
                <tr key={o.id} className="border-b last:border-0">
                  <td className="w-1/3 py-2 pr-3 align-top">
                    {o.nombre}
                    {!o.activa && <span className="ml-2 text-xs text-slate-400">(cerrada)</span>}
                  </td>
                  <td className="space-y-2 py-2">
                    <CampoGuardable
                      inicial={o.responsable ?? ''}
                      etiqueta={`Responsable de ${o.nombre}`}
                      placeholder="Ingeniero o residente"
                      guardar={async (v) => {
                        await guardarResponsable(o.id, v);
                        void cliente.invalidateQueries({ queryKey: ['catalogo-obras'] });
                      }}
                    />
                    <CampoGuardable
                      inicial={o.contratista ?? ''}
                      etiqueta={`Contratista de ${o.nombre}`}
                      placeholder="Contratista o cliente"
                      guardar={async (v) => {
                        await guardarContratista(o.id, v);
                        void cliente.invalidateQueries({ queryKey: ['catalogo-obras'] });
                      }}
                    />
                  </td>
                </tr>
              ))}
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
