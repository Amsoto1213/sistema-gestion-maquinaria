// Piezas reutilizables de los esquemas Zod (los nuevos formularios las comparten).
import { z } from "zod";

// "" -> null, "12,5" -> 12.5
export const numOpcional = z.preprocess(
  (v) => (v === "" || v == null ? null : Number(String(v).replace(",", "."))),
  z.number({ invalid_type_error: "Debe ser un número" }).min(0, "No puede ser negativo").nullable()
);

export const numRequerido = z.preprocess(
  (v) => (v === "" || v == null ? undefined : Number(String(v).replace(",", "."))),
  z.number({ required_error: "Obligatorio", invalid_type_error: "Debe ser un número" }).min(0, "No puede ser negativo")
);

export const textoOpcional = z.preprocess(
  (v) => (typeof v === "string" && v.trim() === "" ? null : v),
  z.string().trim().nullable().optional()
);

export const fechaISO = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Fecha inválida");

// Para mostrar cálculos en pantalla
export const aNumero = (v: unknown) => {
  if (v === "" || v == null) return null;
  const n = Number(String(v).replace(",", "."));
  return Number.isFinite(n) ? n : null;
};
