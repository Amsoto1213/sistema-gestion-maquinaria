import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { Firma } from '../firma/Firma';
import { FirmarAqui } from '../firma/FirmarAqui';
import { firmarEntrega, type PapelEntrega, type TablaEntrega } from '../firma/firmarEnPanel';
import { horaColombia } from '../reportes/formato';
import { laFirma, traerEvidencias } from './evidencias';

/**
 * Firmas y fotos de un tanqueo o un viaje: la de quien recibe (S4) y la del
 * conductor o el encargado que lo reporta (HU-38). Llegan después del reporte.
 * La que falte la puede hacer esa misma persona aquí, en la pantalla del panel.
 */
export function EvidenciasReporte({ tabla, reporte: r, rotuloReporta, reporta, recibe, soloFirmas = false }: {
  tabla: TablaEntrega;
  reporte: { client_id: string; estado: string; hecho_por: { nombre: string } | null };
  /** "Conductor", "Quien despachó". */
  rotuloReporta: string;
  reporta: string;
  recibe: string;
  /** Recién creado en el panel: no hay fotos que mostrar. */
  soloFirmas?: boolean;
}) {
  const cliente = useQueryClient();
  const [firmando, setFirmando] = useState<PapelEntrega | null>(null);
  const [hecho, setHecho] = useState(false);
  const evidencias = useQuery({
    queryKey: ['evidencias', r.client_id],
    queryFn: () => traerEvidencias([r.client_id]),
    // La URL firmada vence a los 10 minutos.
    staleTime: 5 * 60_000,
  });
  const lista = evidencias.data ?? [];
  const fotos = lista.filter((e) => e.categoria === 'foto' && e.url);
  const falta = evidencias.isPending ? 'Cargando…' : r.hecho_por ? 'Sin firma: se hizo en el panel' : 'Sin firma o aún no llega del celular';
  const firmas: [PapelEntrega, string, string][] = [
    ['recibe', 'Quien recibe', recibe],
    ['reporta', rotuloReporta, reporta],
  ];

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap gap-x-10 gap-y-3 text-sm">
        {firmas.map(([papel, titulo, quien]) => {
          const f = laFirma(lista, papel);
          return (
            <Firma
              key={papel}
              titulo={titulo}
              quien={quien}
              url={f?.url ?? null}
              falta={f ? 'Firmado, pero la imagen no cargó' : falta}
              enPanel={f?.enPanel ? `Firmó en el panel, con el usuario de ${f.enPanel.usuario}, ${horaColombia(f.enPanel.cuando)}` : null}
              alFirmar={evidencias.isSuccess && !f && r.estado !== 'anulado' ? () => (setHecho(false), setFirmando(papel)) : null}
            />
          );
        })}
        {!soloFirmas && <div>
          <p className="text-slate-600">Fotos</p>
          {fotos.length === 0 && <p className="my-1 text-slate-500">{evidencias.isPending ? 'Cargando…' : 'Ninguna'}</p>}
          <div className="my-1 flex flex-wrap gap-2">
            {fotos.map((f, i) => (
              <a key={i} href={f.url!} target="_blank" rel="noreferrer" title="Ver la foto completa">
                <img src={f.url!} alt={`Foto ${i + 1}`} className="h-16 w-16 rounded border object-cover" loading="lazy" />
              </a>
            ))}
          </div>
        </div>}
        {evidencias.isError && <p className="w-full text-red-600">No se pudieron cargar las firmas y las fotos.</p>}
      </div>
      {firmando && (
        <FirmarAqui
          key={firmando}
          quien={(firmando === 'recibe' ? recibe : reporta) ? `de ${firmando === 'recibe' ? recibe : reporta}` : 'de quien recibe'}
          guardar={(d) => firmarEntrega({ tabla, clientId: r.client_id, papel: firmando, png: d.png })}
          onCerrar={() => setFirmando(null)}
          onHecho={() => {
            void cliente.invalidateQueries({ queryKey: ['evidencias', r.client_id] });
            void cliente.invalidateQueries({ queryKey: ['comprobantes'] });
            setFirmando(null);
            setHecho(true);
          }}
        />
      )}
      {hecho && <p role="status" className="text-sm text-emerald-700">Firma guardada.</p>}
    </div>
  );
}
