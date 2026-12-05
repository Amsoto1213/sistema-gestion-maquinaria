import { z } from 'zod';

/** Cierre de una novedad: orden de trabajo y mecánico obligatorios. */
export const cierreSchema = z.object({
  ordenTrabajo: z.string().trim().min(1, 'Escriba la orden de trabajo.'),
  mecanico: z.string().trim().min(1, 'Escriba quién la reparó.'),
  corregidaEn: z.string().regex(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/).or(z.literal('')),
});

export type Cierre = z.infer<typeof cierreSchema>;
