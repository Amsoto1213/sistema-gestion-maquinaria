import type { Equipo } from "../features/reportes/EquipoSelect";

export type EquipoConKm = Equipo & { km_actual: number | null };

type Tipo = { nombre?: string; medicion?: string };
type EquipoBasico = { codigo?: string; nombre?: string; tipos_equipo?: unknown } | null;

// Equipos que se miden en kilómetros (el resto, en horas). Un solo lugar para ajustar la regla.
// A largo plazo conviene que lo diga la BD (tipos_equipo.medicion) y estas listas sobren.
const CODIGOS_KM = ["VOL", "VH", "CAM", "MT"];          // el código empieza por...
const NOMBRES_KM_EMPIEZA = ["MOTONIVELADORA"];          // el nombre empieza por...
const NOMBRES_KM_CONTIENE = ["VOLQUETA", "VEHICULO", "CAMION"]; // el nombre contiene...

const sinTildes = (s: string) => s.normalize("NFD").replace(/\p{Diacritic}/gu, "").toUpperCase();

export function obtenerMedicion(eq: EquipoBasico): "horas" | "kilometros" {
  if (!eq) return "horas";
  const te = (Array.isArray(eq.tipos_equipo) ? eq.tipos_equipo[0] : eq.tipos_equipo) as Tipo | null | undefined;

  // 1. Lo que diga la base de datos
  if (te?.medicion === "kilometros" || te?.medicion === "km") return "kilometros";

  // 2. Detección por código o nombre
  const codigo = sinTildes(String(eq.codigo ?? ""));
  const nombre = sinTildes(`${eq.nombre ?? ""} ${te?.nombre ?? ""}`.trim());   // nombre del equipo y de su tipo
  if (
    CODIGOS_KM.some((p) => codigo.startsWith(p)) ||
    NOMBRES_KM_EMPIEZA.some((p) => nombre.startsWith(p)) ||
    NOMBRES_KM_CONTIENE.some((p) => nombre.includes(p))
  ) {
    return "kilometros";
  }
  return "horas";
}

export const esVehiculo = (eq: EquipoBasico) => obtenerMedicion(eq) === "kilometros";