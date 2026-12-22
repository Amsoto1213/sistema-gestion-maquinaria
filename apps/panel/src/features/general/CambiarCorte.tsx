import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { hoyColombia } from '../rendimiento/rendimiento';
import {
  CORTE_INICIAL, errorCorte, guardarCorte, textoPeriodo, ULTIMO_DIA, periodoDelCorte, ultimosPeriodos, type Corte,
} from './cortes';

const entrada = 'rounded-md border border-slate-300 px-2 py-1 text-sm';
const DIAS_DEL_MES = Array.from({ length: ULTIMO_DIA }, (_, i) => i + 1);

function DiaCierre({ etiqueta, valor, onCambio }: { etiqueta: string; valor: number; onCambio: (dia: number) => void }) {
  return (
    <select aria-label={etiqueta} className={entrada} value={valor} onChange={(e) => onCambio(Number(e.target.value))}>
      {DIAS_DEL_MES.map((d) => <option key={d} value={d}>{d === ULTIMO_DIA ? 'último del mes' : d}</option>)}
    </select>
  );
}

/** La administradora decide cada cuánto corta. Solo cambia las fechas que se proponen: las cuentas hechas no se tocan. */
export function CambiarCorte({ corte, onGuardado, onCancelar }: { corte: Corte; onGuardado: (c: Corte) => void; onCancelar: () => void }) {
  const cliente = useQueryClient();
  const [modo, setModo] = useState(corte.modo);
  const [mes, setMes] = useState(corte.modo === 'mes' ? corte : (CORTE_INICIAL as Extract<Corte, { modo: 'mes' }>));
  const [dias, setDias] = useState(
    corte.modo === 'dias'
      ? { cada: String(corte.cada), inicio: corte.inicio }
      : { cada: '15', inicio: periodoDelCorte(hoyColombia(), corte).desde },
  );
  const nuevo: Corte = modo === 'mes' ? mes : { modo, cada: dias.cada === '' ? NaN : Number(dias.cada), inicio: dias.inicio };
  const problema = errorCorte(nuevo);
  const guardar = useMutation({
    mutationFn: () => guardarCorte(nuevo),
    onSuccess: () => {
      cliente.setQueryData(['corte'], nuevo);
      onGuardado(nuevo);
    },
  });

  return (
    <form
      className="mt-4 rounded-md border border-slate-300 bg-slate-50 p-4 text-sm"
      onSubmit={(e) => {
        e.preventDefault();
        if (!problema) guardar.mutate();
      }}
    >
      <fieldset className="space-y-2">
        <legend className="mb-2 font-medium">Cada cuánto se hace el corte</legend>
        <div className="flex flex-wrap items-center gap-2">
          <label className="flex items-center gap-2">
            <input type="radio" name="modo" checked={modo === 'mes'} onChange={() => setModo('mes')} />
            Dos veces al mes: cierra el día
          </label>
          <DiaCierre etiqueta="Primer cierre" valor={mes.cierres[0]} onCambio={(d) => { setModo('mes'); setMes({ ...mes, cierres: [d, mes.cierres[1]] }); }} />
          y el día
          <DiaCierre etiqueta="Segundo cierre" valor={mes.cierres[1]} onCambio={(d) => { setModo('mes'); setMes({ ...mes, cierres: [mes.cierres[0], d] }); }} />
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <label className="flex items-center gap-2">
            <input type="radio" name="modo" checked={modo === 'dias'} onChange={() => setModo('dias')} />
            Cada cierto número de días:
          </label>
          <input
            type="number" min={1} max={93} aria-label="Días de cada corte" className={`${entrada} w-20`} value={dias.cada}
            onChange={(e) => { setModo('dias'); setDias({ ...dias, cada: e.target.value }); }}
          />
          días, contando desde el
          <input
            type="date" aria-label="Fecha en que empieza un corte" className={entrada} value={dias.inicio}
            onChange={(e) => { setModo('dias'); setDias({ ...dias, inicio: e.target.value }); }}
          />
        </div>
      </fieldset>
      <div className="mt-3 flex items-end gap-4">
        <p className={`flex-1 ${problema ? 'text-red-600' : 'text-slate-500'}`}>
          {problema ?? `Corte en curso: ${textoPeriodo(periodoDelCorte(hoyColombia(), nuevo))}. Anterior: ${textoPeriodo(ultimosPeriodos(2, nuevo)[1])}.`}
        </p>
        <div className="flex shrink-0 gap-2">
          <button type="button" className="rounded-md border border-slate-300 bg-white px-3 py-1 text-slate-700" onClick={onCancelar}>Cancelar</button>
          <button type="submit" className="w-40 rounded-md bg-indigo-600 px-3 py-1 text-white disabled:opacity-40" disabled={problema !== null || guardar.isPending}>
            {guardar.isPending ? 'Guardando…' : 'Guardar corte'}
          </button>
        </div>
      </div>
      {guardar.isError && <p className="mt-2 text-right text-red-600">{guardar.error.message}</p>}
    </form>
  );
}
