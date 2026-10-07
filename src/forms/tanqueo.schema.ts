// Contrato del formulario "Control de suministro de combustible" == tabla public.tanqueos.
// NO van: operador_id (sesión), numero (lo genera la BD).
import { z } from "zod";
import { numOpcional, numRequerido, textoOpcional } from "./comunes";

export const tanqueoSchema = z.object({
  client_uuid: z.string().uuid(),
  obra_id: z.string().uuid("Selecciona la obra"),
  equipo_id: z.string().uuid("Selecciona el equipo"),
  fecha_hora: z.string().regex(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/, "Fecha y hora inválidas"),
  ciudad: textoOpcional,
  horometro: numOpcional,        // maquinaria (la obligatoriedad según el tipo de equipo se valida en el componente)
  kilometraje: numOpcional,      // vehículos
  tipo: z.string().min(1, "Selecciona el combustible").pipe(z.enum(["ACPM", "GASOLINA"])),
  galones: numRequerido.pipe(z.number().positive("Debe ser mayor a 0")),
  valor: numOpcional,
  despachado_por: textoOpcional,
  recibido_por: textoOpcional,
});

export type TanqueoInput = z.input<typeof tanqueoSchema>;
export type TanqueoValues = z.output<typeof tanqueoSchema>;

// El input datetime-local no trae zona horaria; Colombia es UTC-5 todo el año.
const aISOBogota = (local: string) => new Date(`${local.length === 16 ? `${local}:00` : local}-05:00`).toISOString();

export const toRowTanqueo = (v: TanqueoValues, operadorId: string) => ({
  ...v,
  fecha_hora: aISOBogota(v.fecha_hora),
  operador_id: operadorId,
  estado: "enviado" as const,
  enviado_at: new Date().toISOString(),
});
