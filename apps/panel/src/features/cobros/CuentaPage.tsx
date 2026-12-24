import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { Link, useParams } from 'react-router';
import { Comprobantes } from '../comprobantes/Comprobantes';
import { diasSinReporte, recibosDe, soloDeCuenta } from '../comprobantes/comprobantes';
import { traerGeneral } from '../general/consulta';
import { descargarBloques } from '../general/excel';
import { calcular } from '../general/general';
import { TablaBloque } from '../general/TablaBloque';
import { hoyColombia } from '../rendimiento/rendimiento';
import { horaColombia } from '../reportes/formato';
import { alcanceDe, anularCuenta, hojasCuenta, periodoDe, traerCuenta, type Cuenta } from './cobros';
import { descargarPdf } from './pdf';

const botonSecundario =
  'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';
const boton = 'w-32 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';

function Anular({ c }: { c: Cuenta }) {
  const cliente = useQueryClient();
  const [abierto, setAbierto] = useState(false);
  const [motivo, setMotivo] = useState('');
  const m = useMutation({
    mutationFn: () => anularCuenta(c.id, motivo),
    // La cuenta, la lista y lo que falta por cobrar cambian juntos.
    onSuccess: () => cliente.invalidateQueries(),
  });
  if (!abierto)
    return (
      <button type="button" className="text-sm text-red-600 hover:underline" onClick={() => setAbierto(true)}>
        Anular esta cuenta
      </button>
    );
  return (
    <div>
      <div className="flex items-end gap-2">
        <label className="flex-1 text-sm">
          Por qué se anula
          <input
            className="block w-full rounded-md border border-slate-300 px-2 py-1 text-sm"
            value={motivo}
            onChange={(e) => setMotivo(e.target.value)}
          />
        </label>
        <button type="button" className={botonSecundario} onClick={() => setAbierto(false)}>
          Cancelar
        </button>
        <button
          type="button"
          className="w-32 shrink-0 rounded-md bg-red-600 px-3 py-1 text-sm text-white disabled:opacity-40"
          disabled={motivo.trim().length < 5 || m.isPending}
          onClick={() => m.mutate()}
        >
          {m.isPending ? 'Anulando…' : 'Anular'}
        </button>
      </div>
      <p className="mt-1 text-xs text-slate-500">Sus reportes se pueden volver a corregir, si no van en otra cuenta. El número no se vuelve a usar.</p>
      {m.isError && <p className="mt-1 text-sm text-red-600">{m.error.message}</p>}
    </div>
  );
}

/** Los recibos de lo que se cobró, más los tanqueos de la misma obra o máquina y fechas (HU-39). */
function ComprobantesCuenta({ c }: { c: Cuenta & { reportes: string[] } }) {
  const general = useQuery({
    queryKey: ['general', 'cuenta', c.id],
    queryFn: () => traerGeneral({ desde: c.desde, hasta: c.hasta, obra: c.obra_id ?? '', equipo: c.equipo_id ?? '' }),
  });
  if (general.isPending) return <p className="text-sm text-slate-500">Trayendo los reportes…</p>;
  if (general.isError) return <p className="text-sm text-red-600">No se pudieron traer los reportes. {general.error.message}</p>;
  const g = calcular(general.data, hoyColombia());
  return (
    <Comprobantes recibos={recibosDe(soloDeCuenta(g, c.reportes))} sinReporte={diasSinReporte(g, general.data.enOtraObra)} archivo={`comprobantes_cuenta_${c.numero}`} />
  );
}

/** Una cuenta de cobro cerrada: se ve, se descarga o se anula, pero no se edita. */
export function CuentaPage() {
  const { id = '' } = useParams();
  const cuenta = useQuery({ queryKey: ['cuenta', id], queryFn: () => traerCuenta(id) });
  const [comprobantes, setComprobantes] = useState(false);
  const descargar = useMutation({
    mutationFn: (c: { cuenta: Cuenta; tipo: 'pdf' | 'excel' }) =>
      c.tipo === 'pdf'
        ? descargarPdf(c.cuenta)
        : descargarBloques(
            hojasCuenta(c.cuenta),
            (hoja) => (hoja === 'Cuenta' ? `H&N Constructores · Cuenta de cobro N.º ${c.cuenta.numero}` : `Detalle de la cuenta de cobro N.º ${c.cuenta.numero}`),
            [
              c.cuenta.anulada_en ? 'ANULADA' : '', `Cobrar a: ${c.cuenta.cobrar_a}`, c.cuenta.nit && `NIT o cédula: ${c.cuenta.nit}`,
              alcanceDe(c.cuenta), periodoDe(c.cuenta), c.cuenta.notas && `Notas: ${c.cuenta.notas}`,
            ].filter(Boolean).join(' · '),
            `cuenta-de-cobro_${c.cuenta.numero}.xlsx`,
            ['Firma'],
          ),
  });

  if (cuenta.isPending) return <main className="p-6 text-sm text-slate-500">Cargando…</main>;
  if (cuenta.isError) return <main className="p-6 text-sm text-red-600">{cuenta.error.message}</main>;
  const c = cuenta.data;
  return (
    <main className="space-y-4 p-6">
      <Link to="/cuentas" className="text-sm text-indigo-700 hover:underline">
        Volver a las cuentas
      </Link>
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex items-start gap-4">
          <div className="flex-1">
            <h2 className="text-base font-semibold">Cuenta de cobro N.º {c.numero}</h2>
            <p className="mt-1 text-sm">
              Cobrar a <span className="font-medium">{c.cobrar_a}</span>
              {c.nit && ` · ${c.nit}`}
            </p>
            <p className="text-sm text-slate-500">
              {alcanceDe(c)} · {periodoDe(c)} · Hecha el {horaColombia(c.creada_en)}
            </p>
            {c.notas && <p className="mt-1 text-sm">{c.notas}</p>}
          </div>
          <div className="flex shrink-0 gap-2">
            {/* Anulada no tiene comprobantes: sus recibos salen del Reporte general. */}
            {!c.anulada_en && (
              <button type="button" className={botonSecundario} aria-expanded={comprobantes} onClick={() => setComprobantes(!comprobantes)}>
                Comprobantes
              </button>
            )}
            <button type="button" className={botonSecundario} disabled={descargar.isPending} onClick={() => descargar.mutate({ cuenta: c, tipo: 'excel' })}>
              Excel
            </button>
            <button type="button" className={boton} disabled={descargar.isPending} onClick={() => descargar.mutate({ cuenta: c, tipo: 'pdf' })}>
              Descargar PDF
            </button>
          </div>
        </div>
        {descargar.isError && <p className="mt-2 text-right text-sm text-red-600">No se pudo descargar. {descargar.error.message}</p>}
        {c.anulada_en && (
          <p className="mt-3 text-sm text-red-600">
            Anulada el {horaColombia(c.anulada_en)}: {c.motivo_anulacion}
          </p>
        )}
      </section>
      {comprobantes && !c.anulada_en && <ComprobantesCuenta c={c} />}
      {hojasCuenta(c).map((h) => (
        <section key={h.nombre} className="space-y-6 rounded-lg bg-white p-5 shadow-sm">
          {h.nombre === 'Detalle' && <h2 className="text-base font-semibold">Detalle de los reportes</h2>}
          {h.bloques.map((b, i) => (
            <TablaBloque key={i} b={b} />
          ))}
        </section>
      ))}
      {!c.anulada_en && (
        <section className="rounded-lg bg-white p-5 shadow-sm">
          <Anular c={c} />
        </section>
      )}
    </main>
  );
}
