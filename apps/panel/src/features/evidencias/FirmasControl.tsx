import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { firmarEnPanel, type Papel } from '../firma/firmarEnPanel';
import { Firma } from '../firma/Firma';
import { FirmarAqui } from '../firma/FirmarAqui';
import type { ReporteDiarioFila } from '../reportes/consulta';
import { horaColombia } from '../reportes/formato';
import { firmaDe, traerEvidencias } from './evidencias';

/**
 * Las dos firmas del control diario (HU-37): la del operario y la del
 * representante de la obra. La imagen llega después del reporte. La que falte
 * la puede hacer esa misma persona aquí, en la pantalla del panel.
 */
export function FirmasControl({ reporte: r }: { reporte: ReporteDiarioFila }) {
  const cliente = useQueryClient();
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
          quien={firmando === 'operario' ? `de ${r.operador?.nombre ?? 'quien operó la máquina'}` : 'del representante de la obra'}
          pideDatos={firmando === 'obra'}
          guardar={(d) => firmarEnPanel({ reporteId: r.id, clientId: r.client_id, papel: firmando, ...d })}
          onCerrar={() => setFirmando(null)}
          onHecho={() => {
            void cliente.invalidateQueries({ queryKey: ['evidencias', r.client_id] });
            void cliente.invalidateQueries({ queryKey: ['cambios', 'reportes_diarios', r.id] });
            void cliente.invalidateQueries({ queryKey: ['reportes'] });
            setFirmando(null);
            setHecho(true);
          }}
        />
      )}
      {hecho && <p className="text-sm text-emerald-700">Firma guardada.</p>}
    </div>
  );
}
