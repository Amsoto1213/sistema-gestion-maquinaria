import { supabase } from "../../lib/supabase";
import { horaColombia } from "../reportes/formato";

/** HU-23: lo que la administradora puede corregir de cada reporte, con motivo. */
export type TablaReporte =
  | "reportes_diarios"
  | "tanqueos"
  | "viajes_material"
  | "preoperacionales";
export type TipoCampo = "numero" | "texto" | "si_no" | "pago" | "lista";
export type Campo = {
  campo: string;
  etiqueta: string;
  tipo: TipoCampo;
  /** No se puede dejar vacío si ya tenía dato. */
  obligatorio?: true;
  /** Para `lista`: opciones fijas [valor, texto] o el catálogo de donde salen. */
  opciones?: [string, string][] | "equipos" | "obras";
  /** Para `lista`: qué significa dejarla vacía. Sin esto no se ofrece. */
  vacio?: string;
};

export const CAMPOS: Record<TablaReporte, Campo[]> = {
  reportes_diarios: [
    { campo: "lectura_final", etiqueta: "Lectura final", tipo: "numero" },
    { campo: "hubo_standby", etiqueta: "Hubo standby", tipo: "si_no" },
    { campo: "recibo", etiqueta: "Recibo", tipo: "texto" },
    { campo: "observaciones", etiqueta: "Observaciones", tipo: "texto" },
  ],
  tanqueos: [
    { campo: "equipo_id", etiqueta: "Máquina", tipo: "lista", opciones: "equipos", vacio: "Bodega" },
    { campo: "obra_id", etiqueta: "Obra", tipo: "lista", opciones: "obras", vacio: "Sin obra" },
    { campo: "lectura", etiqueta: "Lectura", tipo: "numero" },
    { campo: "combustible", etiqueta: "Combustible", tipo: "lista", opciones: [["ACPM", "ACPM"], ["gasolina", "Gasolina"]] },
    { campo: "galones", etiqueta: "Galones", tipo: "numero", obligatorio: true },
    { campo: "precio_galon", etiqueta: "Precio del galón", tipo: "numero", obligatorio: true },
    { campo: "ciudad", etiqueta: "Ciudad", tipo: "texto", obligatorio: true },
    { campo: "valor_cop", etiqueta: "Valor total", tipo: "numero" },
    { campo: "recibo", etiqueta: "Recibo", tipo: "texto" },
    { campo: "entregado_a_nombre", etiqueta: "Quién recibió", tipo: "texto", obligatorio: true },
    { campo: "pagado_hyn", etiqueta: "Quién pagó", tipo: "pago" },
  ],
  viajes_material: [
    { campo: "m3", etiqueta: "m³", tipo: "numero" },
    { campo: "cantera", etiqueta: "Cantera", tipo: "texto" },
    { campo: "recibo", etiqueta: "Remisión", tipo: "texto" },
    { campo: "observaciones", etiqueta: "Observaciones", tipo: "texto" },
  ],
  // Lo inspeccionado no se cambia aquí: el concepto sale de esas respuestas.
  preoperacionales: [
    { campo: "lectura_inicial", etiqueta: "Lectura inicial", tipo: "numero" },
  ],
};

const OTRAS_ETIQUETAS: Record<string, string> = {
  estado: "Estado",
  motivo_revision: "Motivo de revisión",
  lectura_inicial: "Lectura inicial",
  representante_nombre: "Firmó por la obra",
  representante_cedula: "Cédula de quien firmó",
  representante_firmado_en: "Fecha de la firma",
  operario_firmado_en: "Firma del operario en el panel",
};
const ESTADOS: Record<string, string> = {
  enviado: "Enviado",
  a_revisar: "A revisar",
  anulado: "Anulado",
};

export function etiquetaCampo(tabla: TablaReporte, campo: string) {
  return (
    CAMPOS[tabla].find((c) => c.campo === campo)?.etiqueta ??
    OTRAS_ETIQUETAS[campo] ??
    campo
  );
}

export type Valores = Record<string, string>;
export type Original = Record<string, unknown>;

/** Lo que trae el reporte, en texto para el formulario. */
export function valoresDe(tabla: TablaReporte, r: Original): Valores {
  return Object.fromEntries(
    CAMPOS[tabla].map((c) => {
      const v = r[c.campo];
      if (c.tipo === "si_no") return [c.campo, v ? "si" : "no"];
      // Quién pagó tiene tres respuestas: vacío es "sin marcar", no "no".
      if (c.tipo === "pago")
        return [c.campo, v === true ? "si" : v === false ? "no" : ""];
      return [c.campo, v === null || v === undefined ? "" : String(v)];
    }),
  );
}

/** Número con coma o punto decimal, sin separador de miles (12,5 o 12.5). */
const leerNumero = (t: string) =>
  /^\d+([.,]\d+)?$/.test(t.trim()) ? Number(t.trim().replace(",", ".")) : NaN;

const totalTanqueo = (galones: unknown, precio: unknown): number | null => {
  const [g, p] = [galones, precio].map((v) => leerNumero(String(v ?? "")));
  return Number.isFinite(g) && Number.isFinite(p) ? Math.round(g * p) : null;
};

/** El valor total del tanqueo es otro que galones × precio: lo escribió alguien. */
export function valorAMano(r: Original): boolean {
  if (r.valor_cop === null || r.valor_cop === undefined) return false;
  const total = totalTanqueo(r.galones, r.precio_galon);
  return total === null || Math.abs(Number(r.valor_cop) - total) > 1;
}

/** Al cambiar galones o precio, el valor total se vuelve a calcular como en el celular. */
export function conValorTotal(valores: Valores): Valores {
  const total = totalTanqueo(valores.galones, valores.precio_galon);
  return total === null ? valores : { ...valores, valor_cop: String(total) };
}

/** Solo lo que cambió, listo para corregir_reporte. Devuelve el primer error en palabras. */
export function armarCambios(
  tabla: TablaReporte,
  original: Original,
  valores: Valores,
):
  | { ok: true; cambios: Record<string, unknown> }
  | { ok: false; error: string } {
  const cambios: Record<string, unknown> = {};
  for (const c of CAMPOS[tabla]) {
    const texto = (valores[c.campo] ?? "").trim();
    let nuevo: unknown;
    if (c.tipo === "si_no") nuevo = texto === "si";
    else if (c.tipo === "pago") nuevo = texto === "" ? null : texto === "si";
    else if (c.tipo === "texto" || c.tipo === "lista") nuevo = texto === "" ? null : texto;
    else if (texto === "") nuevo = null;
    else {
      const n = leerNumero(texto);
      if (!Number.isFinite(n) || n < 0)
        return { ok: false, error: `Revise ${c.etiqueta.toLowerCase()}.` };
      nuevo = n;
    }
    const antes = original[c.campo];
    const igual =
      c.tipo === "numero"
        ? antes === null || antes === undefined
          ? nuevo === null
          : Number(antes) === nuevo
        : (antes ?? null) === nuevo;
    if (!igual && c.obligatorio && (nuevo === null || nuevo === 0))
      return { ok: false, error: `${c.etiqueta}: no puede quedar vacío.` };
    if (!igual) cambios[c.campo] = nuevo;
  }
  return { ok: true, cambios };
}

/** HU-40: está a revisar porque la persona de campo pidió corregirlo. */
export const pidioCorreccion = (r: Original) =>
  r.estado === "a_revisar" &&
  /^(El operador pide|Pide) corrección: /.test(String(r.motivo_revision ?? ""));

export function validarMotivo(motivo: string): string | null {
  return motivo.trim().length < 5
    ? "Escriba el motivo del cambio (al menos 5 letras)."
    : null;
}

export async function corregir(
  tabla: TablaReporte,
  id: string,
  cambios: Record<string, unknown>,
  motivo: string,
) {
  const { error } = await supabase.rpc("corregir_reporte", {
    p_tabla: tabla,
    p_id: id,
    p_cambios: cambios as never,
    p_motivo: motivo.trim(),
  });
  if (error)
    throw new Error(error.message || "No se pudo guardar la corrección.");
}

export type Cambio = {
  hechoEn: string;
  hechoPor: string;
  motivo: string | null;
  campos: { campo: string; antes: unknown; despues: unknown }[];
};

/** Los ítems configurables se guardan juntos: aquí sale un renglón por ítem que cambió. */
export function cambiosDeItems(antes: unknown, despues: unknown) {
  const a = (antes ?? {}) as Record<string, unknown>;
  const d = (despues ?? {}) as Record<string, unknown>;
  return [...new Set([...Object.keys(a), ...Object.keys(d)])]
    .filter((k) => a[k] !== d[k])
    .map((k) => ({ campo: k, antes: a[k], despues: d[k] }));
}

export async function traerCambios(
  tabla: TablaReporte,
  id: string,
): Promise<Cambio[]> {
  const { data, error } = await supabase.rpc("cambios_reporte", {
    p_tabla: tabla,
    p_id: id,
  });
  if (error)
    throw new Error(error.message || "No se pudieron cargar los cambios.");
  return (data ?? []).map((c) => ({
    hechoEn: c.hecho_en,
    hechoPor: c.hecho_por,
    motivo: c.motivo,
    campos: Object.entries(
      (c.cambios ?? {}) as Record<string, { antes: unknown; despues: unknown }>,
    ).flatMap(([campo, v]) =>
      campo === "datos_extra"
        ? cambiosDeItems(v.antes, v.despues)
        : campo === "cuenta_id" || campo.endsWith("_panel_por")
          ? [] // El motivo ya dice en qué cuenta va, o que se firmó en el panel.
          : [{ campo, antes: v.antes, despues: v.despues }],
    ),
  }));
}

/** Un valor del historial en palabras. `nombres` traduce los ids de máquinas y obras. */
export function textoValor(
  campo: string,
  v: unknown,
  nombres: ReadonlyMap<string, string> = new Map(),
): string {
  if (campo === "equipo_id" || campo === "obra_id")
    return v
      ? (nombres.get(String(v)) ?? "otra")
      : campo === "equipo_id"
        ? "Bodega"
        : "Sin obra";
  if (campo === "combustible") return v === "gasolina" ? "Gasolina" : "ACPM";
  if (campo === "pagado_hyn")
    return v === true ? "H&N" : v === false ? "Por cobrar" : "Sin marcar";
  if (v === null || v === undefined || v === "") return "vacío";
  if (campo === "representante_firmado_en" || campo === "operario_firmado_en")
    return horaColombia(String(v));
  if (campo === "estado") return ESTADOS[String(v)] ?? String(v);
  if (typeof v === "boolean") return v ? "Sí" : "No";
  if (Array.isArray(v)) return v.length ? v.join(", ") : "ninguna";
  if (typeof v === "number")
    return v.toLocaleString("es-CO", { maximumFractionDigits: 3 });
  return String(v);
}
