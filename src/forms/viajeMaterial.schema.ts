// Contrato del formulario "Suministro de materiales" == tabla public.viajes_material.
// NO van: operador_id (sesión), numero y total_m3 (los calcula/genera la BD).
import { z } from "zod";
import { fechaISO, numRequerido, textoOpcional } from "./comunes";

// Del encabezado del talonario de Construarquing. VERIFICAR contra el papel: no es seguro
// si "Arena de Cantera Zahorra" y "Piedra de Enchape Relleno Bayunca" son uno o dos materiales.
export const MATERIALES = [
  "Arena lavada",
  "Arena de Colombia",
  "Arena de Rotinet",
  "Arena de cantera",
  "Zahorra",
  "Piedra",
  "Triturado",
  "Relleno arenoso",
  "China",
  "Piedra de enchape",
  "Relleno Bayunca",
  "Tierra negra",
  "Polvillo",
  "Retiro de escombros",
] as const;

export const OTRO_MATERIAL = "__otro__";

export const viajeMaterialSchema = z
  .object({
    client_uuid: z.string().uuid(),
    obra_id: z.string().uuid("Selecciona la obra"),
    equipo_id: z.string().uuid("Selecciona el vehículo"),
    fecha: fechaISO,
    material: z.string().min(1, "Selecciona el material"),
    material_otro: textoOpcional,
    cantera: textoOpcional,
    m3: numRequerido.pipe(z.number().positive("Debe ser mayor a 0")),
    total_viajes: numRequerido.pipe(z.number().int("Debe ser un número entero").min(1, "Mínimo 1 viaje")),
    hora_inicial: textoOpcional,
    hora_final: textoOpcional,
    abscisa_cargue: textoOpcional,
    abscisa_descargue: textoOpcional,
    despachado_por: textoOpcional,
    transportado_por: textoOpcional,
    recibido_por: textoOpcional,
  })
  .superRefine((v, ctx) => {
    if (v.material === OTRO_MATERIAL && !v.material_otro?.trim()) {
      ctx.addIssue({ code: "custom", path: ["material_otro"], message: "Escribe el material" });
    }
  });

export type ViajeMaterialInput = z.input<typeof viajeMaterialSchema>;
export type ViajeMaterialValues = z.output<typeof viajeMaterialSchema>;

export const toRowViaje = (v: ViajeMaterialValues, operadorId: string) => {
  const { material_otro, ...resto } = v;
  return {
    ...resto,
    material: v.material === OTRO_MATERIAL ? (material_otro ?? "").trim() : v.material,
    operador_id: operadorId,
    estado: "enviado" as const,
    enviado_at: new Date().toISOString(),
  };
};
