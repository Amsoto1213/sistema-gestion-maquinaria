const secundario =
  'w-32 shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';

/** Una firma de un reporte: la imagen, o qué falta y el botón para firmar en esta pantalla. */
export function Firma({ titulo, quien, url, falta, enPanel, alFirmar }: {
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
