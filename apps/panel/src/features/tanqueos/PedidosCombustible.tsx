import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { haceCuanto, traerPedidosPendientes } from './consulta';

/**
 * Pedidos de combustible pendientes (HU-14/HU-16), arriba de Reportes. Se
 * actualiza cada minuto; no aparece si no hay ninguno. Un tanqueo del equipo
 * los cierra solo.
 */
export function PedidosCombustible() {
  const [abierto, setAbierto] = useState(false);
  const pedidos = useQuery({ queryKey: ['pedidos-combustible'], queryFn: traerPedidosPendientes, refetchInterval: 60_000 });
  const lista = pedidos.data ?? [];
  if (lista.length === 0) return null;
  const n = lista.length;

  return (
    <section className="mb-4 rounded-lg border border-sky-300 bg-sky-50 p-4">
      <div className="flex items-center justify-between gap-3">
        <p className="font-medium text-sky-900">
          ⛽ {n === 1 ? '1 pedido de combustible pendiente' : `${n} pedidos de combustible pendientes`}
        </p>
        <button type="button" onClick={() => setAbierto((v) => !v)} className="text-sm text-sky-900 underline">
          {abierto ? 'Ocultar' : 'Ver'}
        </button>
      </div>
      {abierto && (
        <table className="mt-3 w-full text-left text-sm">
          <thead className="text-sky-900">
            <tr>
              {['Pedido', 'Equipo', 'Obra', 'Pidió', 'Nota'].map((t) => (
                <th key={t} className="px-2 py-1 font-medium">{t}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            {lista.map((p) => (
              <tr key={p.id} className="border-t border-sky-200">
                <td className="px-2 py-1 whitespace-nowrap">{haceCuanto(p.capturado_en)}</td>
                <td className="px-2 py-1" title={p.equipo?.tipo}>{p.equipo?.codigo}</td>
                <td className="px-2 py-1">{p.obra?.nombre ?? '—'}</td>
                <td className="px-2 py-1">{p.solicitante?.nombre}</td>
                <td className="px-2 py-1">{p.nota ?? '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
