import type { ReactNode } from "react";
import type { UseFormRegisterReturn } from "react-hook-form";
import type { EquipoConKm } from "../../lib/equipos";
import { EquipoSelect, type Equipo } from "./EquipoSelect";
import type { Obra } from "./useCatalogos";
import { Campo, Ficha, Seccion, btnPrimario, inputCls } from "./ui";

type SeccionEquipoObraProps = {
  titulo?: string;
  etiquetaEquipo?: string;
  equipos: EquipoConKm[];
  equipo: EquipoConKm | null;
  onSelect: (e: EquipoConKm) => void;
  userId: string;
  nombreOperador?: string;
  obras: Obra[];
  obraRegistro: UseFormRegisterReturn;
  obraId: string;
  errorEquipo?: string;
  errorObra?: string;
  children?: ReactNode;
};

// Bloque que se repite en todos los formularios: equipo, serie/placa, operador y obra.
export function SeccionEquipoObra(p: SeccionEquipoObraProps) {
  const obra = p.obras.find((o) => o.id === p.obraId);
  return (
    <Seccion titulo={p.titulo ?? "Equipo y obra"}>
      <Campo como="div" etiqueta={p.etiquetaEquipo ?? "Equipo"} error={p.errorEquipo}>
        <EquipoSelect
          equipos={p.equipos}
          seleccionado={p.equipo}
          onSelect={p.onSelect as (e: Equipo) => void}
          userId={p.userId}
        />
      </Campo>

      {p.equipo && !p.equipo.operador_habitual_id && (
        <p role="note" className="rounded-xl border-2 border-naranja bg-naranja/10 p-3 text-sm font-semibold">
          Este equipo aún no tiene operador. Al enviar el reporte quedará asignado a ti.
        </p>
      )}

      <dl className="grid grid-cols-2 gap-3">
        <Ficha etiqueta="Serie o placa" valor={p.equipo ? p.equipo.placa ?? p.equipo.no_serie : null} />
        <Ficha etiqueta="Operador" valor={p.nombreOperador} />
      </dl>

      <Campo etiqueta="Obra" error={p.errorObra}>
        <select className={inputCls} {...p.obraRegistro}>
          <option value="">Selecciona la obra</option>
          {p.obras.map((o) => (
            <option key={o.id} value={o.id}>
              {o.nombre}
            </option>
          ))}
        </select>
      </Campo>
      <dl>
        <Ficha etiqueta="Dirección de la obra" valor={obra?.direccion} />
      </dl>

      {p.children}
    </Seccion>
  );
}

// Panel oscuro con el resultado calculado (horas, km, m³...)
export function Medidor({ etiqueta, valor, unidad, invalido }: { etiqueta: string; valor: string | null; unidad: string; invalido?: boolean }) {
  return (
    <div
      className="relative -mx-4 overflow-hidden bg-medidor px-4 pb-7 pt-4 [clip-path:polygon(0_0,100%_0,100%_78%,94%_100%,0_100%)]"
      aria-live="polite"
    >
      <span aria-hidden className="absolute -top-2 bottom-0 right-14 w-3 -skew-x-[22deg] bg-naranja" />
      <span aria-hidden className="absolute -top-2 bottom-0 right-24 w-1.5 -skew-x-[22deg] bg-ambar" />
      <p className="text-sm font-semibold text-white/70">{etiqueta}</p>
      <p className={`marca tabular-nums ${invalido ? "text-4xl leading-[1.5] text-white" : "text-6xl text-naranja"}`}>
        {valor == null ? "—" : invalido ? "Revisar" : valor}
        {valor != null && !invalido && <span className="ml-1 text-2xl text-white/60">{unidad}</span>}
      </p>
    </div>
  );
}

export function BarraEnvio({ enviando, errorEnvio, hayErrores }: { enviando: boolean; errorEnvio: string | null; hayErrores: boolean }) {
  return (
    <div className="fixed inset-x-0 bottom-0 border-t border-tinta/15 bg-white px-4 pb-[calc(0.75rem+env(safe-area-inset-bottom))] pt-3 shadow-[0_-8px_24px_rgba(10,35,66,0.10)]">
      <div className="mx-auto max-w-xl">
        {errorEnvio && (
          <p role="alert" className="mb-2 text-sm font-semibold text-error">
            {errorEnvio}
          </p>
        )}
        {hayErrores && !errorEnvio && (
          <p role="alert" className="mb-2 text-sm font-semibold text-error">
            Revisa los campos marcados en rojo.
          </p>
        )}
        <button type="submit" disabled={enviando} className={btnPrimario}>
          {enviando ? "Enviando…" : "Enviar reporte"}
        </button>
      </div>
    </div>
  );
}

export function PantallaResultado({ numero, advertencia, onNuevo }: { numero: number; advertencia: string | null; onNuevo: () => void }) {
  return (
    <div className="mx-auto grid max-w-xl gap-4 p-4">
      <div className="bg-medidor p-5 text-white [clip-path:polygon(0_0,100%_0,100%_78%,94%_100%,0_100%)]">
        <p className="text-sm font-semibold text-white/70">Reporte enviado</p>
        <p className="marca pb-3 text-5xl tabular-nums text-naranja">N.° {numero}</p>
      </div>
      {advertencia && (
        <p role="status" className="rounded-xl border-2 border-tinta/25 bg-white p-3 font-semibold">
          {advertencia}
        </p>
      )}
      <button type="button" onClick={onNuevo} className={btnPrimario}>
        Nuevo reporte
      </button>
    </div>
  );
}
