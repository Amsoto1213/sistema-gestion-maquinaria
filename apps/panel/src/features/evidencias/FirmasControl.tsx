import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useRef, useState } from 'react';
import { firmarEnPanel, type Papel } from '../firma/firmarEnPanel';
import { PadFirma, type PadFirmaHandle } from '../firma/PadFirma';
import type { ReporteDiarioFila } from '../reportes/consulta';
import { horaColombia } from '../reportes/formato';
import { firmaDe, traerEvidencias } from './evidencias';

const secundario =
  'w-32 shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';
const entrada = 'mt-1 block w-full rounded-md border border-slate-300 bg-white px-2 py-1.5 text-sm';

/**
 * Las dos firmas del control diario (HU-37): la del operario y la del
 * representante de la obra. La imagen llega después del reporte. La que falte
 * la puede hacer esa misma persona aquí, en la pantalla del panel.
 */
export function FirmasControl({ reporte: r }: { reporte: ReporteDiarioFila }) {
  const [firmando, setFirmando] = useState<Papel | null>(null);
  const [hecho, setHecho] = useState(false);
  const evidencias = useQuery({
    queryKey: ['evidencias', r.client_id],
    queryFn: () => traerEvidencias([r.client_id]),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });
  const lista = evidencias.data ?? [];
  const falta = evidencias.isPending ? 'Cargando…' : r.hecho_por ? 'Sin firma: el control se hizo en el panel' : 'Sin firma o aún no llega del celular';
  const operario = firmaDe(lista, 'operario');
  const abierto = r.estado !== 'anulado';
  const abrir = (p: Papel) => () => (setHecho(false), setFirmando(p));

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap gap-x-10 gap-y-3 text-sm">
        <Firma
          titulo="Operario"
          quien={r.operador?.nombre ?? ''}
          url={operario}
          falta={falta}
          enPanel={r.operario_firmado_en && r.operario_panel ? `Firmó en el panel, con el usuario de ${r.operario_panel.nombre}, ${horaColombia(r.operario_firmado_en)}` : null}
          alFirmar={abierto && evidencias.isSuccess && !operario && !r.operario_firmado_en ? abrir('operario') : null}
        />
        <Firma
          titulo="Representante de la obra"
          quien={
            r.representante_firmado_en
              ? [r.representante_nombre, r.representante_cedula && `C.C. ${r.representante_cedula}`, horaColombia(r.representante_firmado_en)]
                  .filter(Boolean)
                  .join(' · ')
              : ''
          }
          url={firmaDe(lista, 'representante')}
          falta={r.representante_firmado_en ? (evidencias.isPending ? 'Cargando…' : 'La imagen aún no llega del celular') : 'Sin firma'}
          enPanel={r.obra_panel ? `Firmó en el panel, con el usuario de ${r.obra_panel.nombre}` : null}
          alFirmar={abierto && !r.representante_firmado_en ? abrir('obra') : null}
        />
        {r.firmado_en && (
          <p className="w-full text-xs text-slate-500">
            Firma anterior de la administradora ({horaColombia(r.firmado_en)}): queda solo como historial.
          </p>
        )}
        {evidencias.isError && <p className="w-full text-red-600">No se pudieron cargar las firmas.</p>}
      </div>
      {firmando && (
        <FirmarAqui
          key={firmando}
          reporte={r}
          papel={firmando}
          onCerrar={() => setFirmando(null)}
          onHecho={() => (setFirmando(null), setHecho(true))}
        />
      )}
      {hecho && <p className="text-sm text-emerald-700">Firma guardada.</p>}
    </div>
  );
}

function Firma({ titulo, quien, url, falta, enPanel, alFirmar }: {
  titulo: string; quien: string; url: string | null; falta: string; enPanel: string | null; alFirmar: (() => void) | null;
}) {
  return (
    <div>
      <p className="text-slate-600">{titulo}</p>
      {url ? (
        <img src={url} alt={`Firma: ${titulo}`} className="my-1 h-16 rounded border bg-white px-2" />
      ) : (
        <p className="my-1 text-slate-500">{falta}</p>
      )}
      {quien && <p className="text-xs text-slate-600">{quien}</p>}
      {enPanel && <p className="text-xs text-slate-500">{enPanel}</p>}
      {alFirmar && (
        <button type="button" onClick={alFirmar} aria-label={`Firmar aquí: ${titulo}`} className={`${secundario} mt-2`}>
          Firmar aquí
        </button>
      )}
    </div>
  );
}

/** El recuadro para que firme la persona misma. La administradora no firma por nadie. */
function FirmarAqui({ reporte: r, papel, onCerrar, onHecho }: { reporte: ReporteDiarioFila; papel: Papel; onCerrar: () => void; onHecho: () => void }) {
  const cliente = useQueryClient();
  const pad = useRef<PadFirmaHandle>(null);
  const [nombre, setNombre] = useState('');
  const [cedula, setCedula] = useState('');
  const m = useMutation({
    mutationFn: async () =>
      firmarEnPanel({ reporteId: r.id, clientId: r.client_id, papel, nombre, cedula, png: (await pad.current?.aPng()) ?? null }),
    onSuccess: () => {
      void cliente.invalidateQueries({ queryKey: ['evidencias', r.client_id] });
      void cliente.invalidateQueries({ queryKey: ['cambios', 'reportes_diarios', r.id] });
      void cliente.invalidateQueries({ queryKey: ['reportes'] });
      onHecho();
    },
  });
  const quien = papel === 'operario' ? `de ${r.operador?.nombre ?? 'quien operó la máquina'}` : 'del representante de la obra';

  return (
    <form
      className="max-w-xl rounded-md border border-slate-300 bg-white p-3 text-sm"
      onSubmit={(e) => {
        e.preventDefault();
        if (!m.isPending) m.mutate();
      }}
    >
      <p className="font-medium">Firma {quien}</p>
      <p className="mt-1 text-slate-600">Debe firmar esa persona, no otra. Queda anotado que firmó en el panel, la hora y con qué usuario.</p>
      {papel === 'obra' && (
        <div className="mt-3 grid grid-cols-2 gap-3">
          <label>
            Nombre de quien firma
            <input className={entrada} maxLength={120} autoComplete="off" value={nombre} onChange={(e) => (m.reset(), setNombre(e.target.value))} />
          </label>
          <label>
            Cédula
            <input className={entrada} maxLength={30} autoComplete="off" value={cedula} onChange={(e) => (m.reset(), setCedula(e.target.value))} />
          </label>
        </div>
      )}
      <div className="mt-3">
        <PadFirma ref={pad} onCambio={() => m.reset()} />
      </div>
      <div className="mt-3 flex justify-end gap-2">
        <button type="button" className={secundario} disabled={m.isPending} onClick={onCerrar}>Cancelar</button>
        <button type="button" className={secundario} disabled={m.isPending} onClick={() => pad.current?.borrar()}>Borrar</button>
        <button type="submit" disabled={m.isPending} className="w-40 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40">
          {m.isPending ? 'Guardando…' : 'Guardar firma'}
        </button>
      </div>
      {m.isError && <p className="mt-2 text-right text-red-600">{m.error.message}</p>}
    </form>
  );
}
