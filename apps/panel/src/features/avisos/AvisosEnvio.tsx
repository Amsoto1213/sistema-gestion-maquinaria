import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { horaColombia } from '../reportes/formato';
import { resumenDatos, textoEstadoAviso, textoTipo, traerAvisos } from './avisos';

/**
 * Aviso arriba de Reportes: reportes que el celular no pudo enviar porque el
 * servidor los rechazó. Se actualiza cada minuto y al volver a la pestaña; no
 * aparece si no hay ninguno.
 */
export function AvisosEnvio() {
  const [abierto, setAbierto] = useState(false);
  const avisos = useQuery({ queryKey: ['avisos-envio'], queryFn: traerAvisos, refetchInterval: 60_000 });

  const lista = avisos.data ?? [];
  if (lista.length === 0) return null;
  const n = lista.length;

  return (
    <section className="mb-4 rounded-lg border border-amber-300 bg-amber-50 p-4" role="alert">
      <div className="flex items-center justify-between gap-3">
        <p className="font-medium text-amber-900">
          ⚠ {n === 1 ? '1 reporte no se pudo enviar' : `${n} reportes no se pudieron enviar`}
        </p>
        <button type="button" onClick={() => setAbierto((v) => !v)} className="text-sm text-amber-900 underline">
          {abierto ? 'Ocultar' : 'Ver'}
        </button>
      </div>
      {abierto && (
        <div className="mt-3 overflow-x-auto">
          <table className="w-full text-left text-sm">
            <thead className="text-amber-900">
              <tr>
                {['Hecho', 'Tipo', 'Operador', 'Equipo', 'Obra', 'Estado', 'Lo que llenó', 'Error'].map((t) => (
                  <th key={t} className="px-2 py-1 font-medium whitespace-nowrap">{t}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {lista.map((a) => (
                <tr key={a.client_id} className="border-t border-amber-200 align-top">
                  <td className="px-2 py-1 whitespace-nowrap">{horaColombia(a.capturado_en)}</td>
                  <td className="px-2 py-1">{textoTipo(a.tipo)}</td>
                  <td className="px-2 py-1">{a.operador_nombre}</td>
                  <td className="px-2 py-1">{a.equipo_codigo ?? '—'}</td>
                  <td className="px-2 py-1">{a.obra_nombre ?? '—'}</td>
                  <td className="px-2 py-1">
                    {textoEstadoAviso(a.intentos, a.detenido)}
                    {a.ultimo_aviso_en && (
                      <div className="text-xs whitespace-nowrap text-slate-600">
                        Último intento: {horaColombia(a.ultimo_aviso_en)}
                      </div>
                    )}
                  </td>
                  <td className="px-2 py-1">{resumenDatos(a.tipo, a.datos) || '—'}</td>
                  <td className="max-w-64 truncate px-2 py-1 text-slate-600" title={a.error ?? undefined}>{a.error}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <p className="mt-2 text-xs text-amber-900">
            Cuando el reporte llegue, el aviso desaparece solo. Si dice “Detenido”, pídale al operador que abra la app y pulse Reintentar.
          </p>
        </div>
      )}
    </section>
  );
}
