import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { Link, useNavigate } from 'react-router';
import { FilaClic } from '../marco/Fila';
import { TIPOS_REPORTE } from '../reportes/filtros';
import { fechaCorta } from '../reportes/formato';
import { enlacePedido, traerPedidos } from './pedidos';

/**
 * HU-40: reportes que la gente de campo pidió corregir, de cualquier tipo y día.
 * No aparece si no hay ninguno. Sale de aquí al corregirlo, darlo por revisado o
 * anularlo.
 */
export function PedidosCorreccion() {
  const [abierto, setAbierto] = useState(false);
  const ir = useNavigate();
  const pedidos = useQuery({ queryKey: ['reportes', 'pedidos-correccion'], queryFn: traerPedidos, refetchInterval: 60_000 });
  if (pedidos.isError) return <p className="mb-4 text-sm text-red-600">{pedidos.error.message}</p>;
  const lista = pedidos.data ?? [];
  if (lista.length === 0) return null;

  return (
    <section className="mb-4 rounded-lg border border-amber-300 bg-amber-50 p-4">
      <div className="flex items-center justify-between gap-3">
        <p className="font-medium text-amber-900">
          {lista.length === 1 ? '1 reporte con corrección pedida' : `${lista.length} reportes con corrección pedida`}
        </p>
        <button type="button" onClick={() => setAbierto((v) => !v)} className="w-16 shrink-0 text-right text-sm text-amber-900 underline">
          {abierto ? 'Ocultar' : 'Ver'}
        </button>
      </div>
      {abierto && (
        <div className="mt-3 max-h-80 overflow-y-auto">
          <table className="w-full text-left text-sm">
            <thead className="text-amber-900">
              <tr>
                {['Fecha', 'Reporte', 'Equipo', 'Pidió', 'Qué hay que corregir', ''].map((t) => <th key={t} className="px-2 py-1 font-medium">{t}</th>)}
              </tr>
            </thead>
            <tbody>
              {lista.map((p) => (
                <FilaClic key={p.id} alAbrir={() => void ir(enlacePedido(p))} className="border-t border-slate-200">
                  <td className="px-2 py-1 whitespace-nowrap">{fechaCorta(p.fecha)}</td>
                  <td className="px-2 py-1 whitespace-nowrap">{TIPOS_REPORTE[p.tipo].etiqueta}</td>
                  <td className="px-2 py-1 whitespace-nowrap">{p.equipo ?? 'Bodega'}</td>
                  <td className="px-2 py-1">{p.persona}</td>
                  <td className="px-2 py-1">{p.nota}</td>
                  <td className="px-2 py-1 text-right">
                    <Link to={enlacePedido(p)} className="text-indigo-700 hover:underline">Abrir</Link>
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
