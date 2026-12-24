import { useMutation } from '@tanstack/react-query';
import { useRef, useState } from 'react';
import { PadFirma, type PadFirmaHandle } from './PadFirma';

const secundario =
  'w-32 shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40';
const entrada = 'mt-1 block w-full rounded-md border border-slate-300 bg-white px-2 py-1.5 text-sm';

type Datos = { nombre: string; cedula: string; png: Blob | null };

/** El recuadro para que firme la persona misma. La administradora no firma por nadie. */
export function FirmarAqui({ quien, pideDatos = false, guardar, onCerrar, onHecho }: {
  /** "de Pedro", "del representante de la obra". */
  quien: string;
  /** Pide nombre y cédula: el reporte no dice quién es. */
  pideDatos?: boolean;
  guardar: (d: Datos) => Promise<void>;
  onCerrar: () => void;
  onHecho: () => void;
}) {
  const pad = useRef<PadFirmaHandle>(null);
  const [nombre, setNombre] = useState('');
  const [cedula, setCedula] = useState('');
  const m = useMutation({
    mutationFn: async () => guardar({ nombre, cedula, png: (await pad.current?.aPng()) ?? null }),
    onSuccess: onHecho,
  });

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
      {pideDatos && (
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
      {m.isError && <p role="alert" className="mt-2 text-right text-red-600">{m.error.message}</p>}
    </form>
  );
}
