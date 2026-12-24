import { useMutation, useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { avisosDe, conFirmasDePanel, MAX_RECIBOS, TIPOS, type diasSinReporte, type Recibo, type TipoRecibo } from './comprobantes';
import { traerImagenes, traerSoportes } from './consulta';
import simbolo from './simbolo.png';
import { armarWord } from './word';

async function descargar(recibos: Recibo[], soportes: Awaited<ReturnType<typeof traerSoportes>>, archivo: string, avance: (texto: string) => void) {
  const imagenes = await traerImagenes(recibos, soportes.firmas, (k, total) => avance(total === 0 ? '' : `Trayendo firmas: ${k} de ${total}`));
  avance('Armando el Word…');
  const logo = new Uint8Array(await (await fetch(simbolo)).arrayBuffer());
  const [{ Packer }, documento] = await Promise.all([import('docx'), armarWord(conFirmasDePanel(recibos, soportes.enPanel), soportes.corregidos, imagenes, logo)]);
  const enlace = document.createElement('a');
  enlace.href = URL.createObjectURL(await Packer.toBlob(documento));
  enlace.download = archivo;
  enlace.click();
  URL.revokeObjectURL(enlace.href);
}

/**
 * HU-39: escoge qué recibos van y descarga el Word. Nada se guarda: se arma en
 * ese momento con lo que digan los reportes.
 */
export function Comprobantes({ recibos, sinReporte, archivo }: {
  recibos: Recibo[];
  sinReporte: ReturnType<typeof diasSinReporte>;
  /** Nombre del archivo, sin extensión. */
  archivo: string;
}) {
  const [quitados, setQuitados] = useState<TipoRecibo[]>([]);
  const [avance, setAvance] = useState('');
  const elegidos = recibos.filter((r) => !quitados.includes(r.tipo));
  const soportes = useQuery({
    queryKey: ['comprobantes', recibos.map((r) => r.id)],
    queryFn: () => traerSoportes(recibos),
    enabled: recibos.length > 0,
  });
  const m = useMutation({
    mutationFn: () => descargar(elegidos, soportes.data!, `${archivo}.docx`, setAvance),
    onSettled: () => setAvance(''),
  });
  const muchos = elegidos.length > MAX_RECIBOS;
  const avisos = soportes.data ? avisosDe(elegidos, soportes.data.firmas, sinReporte) : [];

  return (
    <section className="rounded-lg bg-white p-5 shadow-sm" aria-label="Comprobantes">
      <div className="flex items-start gap-4">
        <div className="flex-1">
          <h2 className="text-base font-semibold">Comprobantes en Word</h2>
          <p className="mt-1 text-sm text-slate-500">Un recibo por cada reporte, con sus firmas. Lo que el reporte no tenga sale en blanco.</p>
          <div className="mt-3 flex flex-wrap gap-5 text-sm">
            {TIPOS.map(({ tipo, etiqueta }) => {
              const k = recibos.filter((r) => r.tipo === tipo).length;
              return (
                <label key={tipo} className="flex items-center gap-2">
                  <input
                    type="checkbox"
                    checked={k > 0 && !quitados.includes(tipo)}
                    disabled={k === 0 || m.isPending}
                    onChange={() => setQuitados((q) => (q.includes(tipo) ? q.filter((x) => x !== tipo) : [...q, tipo]))}
                  />
                  {etiqueta} ({k})
                </label>
              );
            })}
          </div>
        </div>
        <button
          type="button"
          className="w-40 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40"
          disabled={elegidos.length === 0 || muchos || !soportes.data || m.isPending}
          onClick={() => m.mutate()}
        >
          {m.isPending ? 'Preparando…' : 'Descargar Word'}
        </button>
      </div>
      <div className="mt-3 text-sm">
        {recibos.length === 0 ? (
          <p className="text-slate-500">No hay reportes para hacer recibos.</p>
        ) : muchos ? (
          <p className="text-red-600">Son {elegidos.length} recibos. Acorte las fechas o quite un tipo: máximo {MAX_RECIBOS}.</p>
        ) : soportes.isPending ? (
          <p className="text-slate-500">Revisando firmas…</p>
        ) : soportes.isError ? (
          <p className="text-red-600">No se pudieron revisar las firmas. Intente de nuevo.</p>
        ) : avisos.length > 0 ? (
          <div className="rounded-md bg-amber-50 px-3 py-2 text-amber-900">
            <p className="font-medium">Antes de enviarlos:</p>
            <ul className="list-disc pl-5">{avisos.map((a) => <li key={a}>{a}</li>)}</ul>
          </div>
        ) : elegidos.length > 0 ? (
          <p className="text-emerald-700">Todos tienen sus firmas y ninguno está por revisar.</p>
        ) : null}
        {avance && <p className="mt-2 text-right text-slate-500">{avance}</p>}
        {m.isError && <p className="mt-2 text-right text-red-600">{m.error.message}</p>}
      </div>
    </section>
  );
}
