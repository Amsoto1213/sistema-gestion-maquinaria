import { useEffect, useState } from 'react';
import {
  OPCIONES_TEMA,
  guardarPreferencia,
  leerPreferencia,
  preferenciaGuardada,
  seguirSistema,
  type PreferenciaTema,
} from './tema';

/** Selector de tema del encabezado. Ancho fijo para no mover a sus vecinos. */
export function SelectorTema() {
  const [pref, setPref] = useState<PreferenciaTema>(preferenciaGuardada);

  useEffect(() => seguirSistema(pref), [pref]);

  return (
    <select
      aria-label="Tema de la pantalla"
      value={pref}
      onChange={(e) => {
        const nueva = leerPreferencia(e.target.value);
        guardarPreferencia(nueva);
        setPref(nueva);
      }}
      className="w-40 shrink-0 rounded-md border border-slate-300 bg-white px-2 py-1 text-slate-700"
    >
      {OPCIONES_TEMA.map((o) => (
        <option key={o.valor} value={o.valor}>
          {o.etiqueta}
        </option>
      ))}
    </select>
  );
}
