import { useMemo, useState } from "react";
import { inputCls } from "./ui";

export type Equipo = {
  id: string;
  codigo: string;
  nombre: string;
  marca: string | null;
  linea: string | null;
  placa: string | null;
  no_serie: string | null;
  obra_id: string | null;
  operador_habitual_id: string | null;
  horometro_actual: number;
  tipos_equipo: { nombre: string; medicion: "horas" | "km" } | null;
};

const norm = (s: string) => s.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase();
const etiqueta = (e: Equipo) => `${e.codigo} - ${e.nombre}`;

type Props = {
  equipos: Equipo[];
  seleccionado: Equipo | null;
  onSelect: (e: Equipo) => void;
  userId: string;
};

function Asignacion({ equipo, userId }: { equipo: Equipo; userId: string }) {
  if (equipo.operador_habitual_id === userId)
    return <span className="mt-1 inline-block rounded-full bg-tinta px-2 py-0.5 text-xs font-semibold text-naranja">Tu equipo</span>;
  if (equipo.operador_habitual_id)
    return <span className="mt-1 inline-block rounded-full bg-tinta/10 px-2 py-0.5 text-xs font-semibold">De otro operador</span>;
  return <span className="mt-1 inline-block rounded-full bg-naranja/20 px-2 py-0.5 text-xs font-semibold">Sin operador</span>;
}

export function EquipoSelect({ equipos, seleccionado, onSelect, userId }: Props) {
  const [consulta, setConsulta] = useState("");
  const [abierto, setAbierto] = useState(false);

  const filtrados = useMemo(() => {
    const q = norm(consulta.trim());
    if (!q) return equipos;
    return equipos.filter((e) =>
      norm([e.codigo, e.nombre, e.placa, e.no_serie, e.marca].filter(Boolean).join(" ")).includes(q)
    );
  }, [equipos, consulta]);

  return (
    <div className="relative">
      <input
        role="combobox"
        aria-expanded={abierto}
        aria-controls="lista-equipos"
        autoComplete="off"
        className={inputCls}
        placeholder="Busca por código, placa o serie"
        value={abierto ? consulta : seleccionado ? etiqueta(seleccionado) : consulta}
        onFocus={() => {
          setConsulta("");
          setAbierto(true);
        }}
        onChange={(e) => {
          setConsulta(e.target.value);
          setAbierto(true);
        }}
        onBlur={() => setAbierto(false)}
      />
      {abierto && (
        <ul
          id="lista-equipos"
          role="listbox"
          className="absolute z-20 mt-1 max-h-72 w-full overflow-auto rounded-xl border-2 border-tinta/30 bg-white shadow-lg"
        >
          {filtrados.length === 0 && <li className="px-3 py-3 text-tinta/60">Ningún equipo coincide</li>}
          {filtrados.map((e) => (
            <li
              key={e.id}
              role="option"
              aria-selected={e.id === seleccionado?.id}
              onMouseDown={(ev) => ev.preventDefault()}
              onClick={() => {
                onSelect(e);
                setAbierto(false);
              }}
              className="cursor-pointer border-b border-tinta/10 px-3 py-3 active:bg-naranja/15"
            >
              <span className="text-lg font-bold">{e.codigo}</span>
              <span className="ml-2">{e.nombre}</span>
              <span className="block text-sm text-tinta/60">{e.placa ?? e.no_serie ?? "Sin placa ni serie"}</span>
              <Asignacion equipo={e} userId={userId} />
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
