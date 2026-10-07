// src/forms/controlDiario.schema.ts
// Contrato del formulario "Control de Trabajo Diario" == tabla public.reportes_diarios (v0.1.4).
// NO van en el formulario: operador_id (sale de la sesión), numero y horas_trabajadas (los genera la BD).
// src/forms/controlDiario.schema.ts
import { z } from "zod";

// Campo numérico opcional: "" -> null, "12,5" -> 12.5
const numOpcional = z.preprocess(
  (v) => (v === "" || v == null ? null : Number(String(v).replace(",", "."))),
  z.number({ invalid_type_error: "Debe ser un número" }).min(0, "No puede ser negativo").nullable().optional()
);

const textoOpcional = z.preprocess(
  (v) => (typeof v === "string" && v.trim() === "" ? null : v),
  z.string().trim().nullable().optional()
);

export const controlDiarioSchema = z
  .object({
    client_uuid: z.string().uuid(),
    obra_id: z.string().uuid("Selecciona la obra"),
    equipo_id: z.string().uuid("Selecciona el equipo"),
    fecha: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Fecha inválida"),

    // Campos de Horómetro (opcionales para dar soporte a vehículos)
    horometro_inicial: numOpcional,
    horometro_final: numOpcional,
    horas_standby: numOpcional.default(0),

    // Campos de Kilometraje (opcionales para dar soporte a maquinaria)
    km_inicial: numOpcional,
    km_final: numOpcional,

    combustible: numOpcional,
    aceite: numOpcional,

    ubicacion_labor: z.string().trim().min(3, "Describe la ubicación y la labor"),

    varado: z.boolean().default(false),
    varado_combustible: z.boolean().default(false),
    pinchado: z.boolean().default(false),
    mantenimiento: z.boolean().default(false),
    otro: textoOpcional,
    observaciones: textoOpcional,

    receptor_nombre: textoOpcional,
    receptor_cargo: textoOpcional,
  })
  .superRefine((v, ctx) => {
    const tieneKm = v.km_inicial != null || v.km_final != null;

    if (tieneKm) {
      // Validaciones para vehículos / volquetas
      if (v.km_inicial == null) {
        ctx.addIssue({ code: "custom", path: ["km_inicial"], message: "Obligatorio" });
      }
      if (v.km_final == null) {
        ctx.addIssue({ code: "custom", path: ["km_final"], message: "Obligatorio" });
      }
      if (v.km_inicial != null && v.km_final != null && v.km_final < v.km_inicial) {
        ctx.addIssue({ code: "custom", path: ["km_final"], message: "Debe ser mayor o igual al inicial" });
      }
    } else {
      // Validaciones para maquinaria pesada (Horómetro)
      if (v.horometro_inicial == null) {
        ctx.addIssue({ code: "custom", path: ["horometro_inicial"], message: "Obligatorio" });
      }
      if (v.horometro_final == null) {
        ctx.addIssue({ code: "custom", path: ["horometro_final"], message: "Obligatorio" });
      }
      if (v.horometro_inicial != null && v.horometro_final != null) {
        const horas = v.horometro_final - v.horometro_inicial;
        if (horas < 0) {
          ctx.addIssue({ code: "custom", path: ["horometro_final"], message: "Debe ser mayor o igual al inicial" });
        } else if (horas > 24) {
          ctx.addIssue({ code: "custom", path: ["horometro_final"], message: "Un día no puede tener más de 24 h" });
        }
      }
    }
  });

export type ControlDiarioValues = z.infer<typeof controlDiarioSchema>;

export const horasTrabajadas = (v: Pick<ControlDiarioValues, "horometro_inicial" | "horometro_final">) =>
  v.horometro_inicial != null && v.horometro_final != null
    ? Math.round((v.horometro_final - v.horometro_inicial) * 10) / 10
    : null;

export const toRow = (v: ControlDiarioValues, operadorId: string) => ({
  ...v,
  operador_id: operadorId,
  estado: "enviado" as const,
  enviado_at: new Date().toISOString(),
});

export type ControlDiarioInput = z.input<typeof controlDiarioSchema>;