import { supabase } from "./supabase";

export const adjuntosHabilitados = import.meta.env.VITE_ADJUNTOS_HABILITADOS === "true";

type Entrada = {
  entidad: "reporte_diario" | "tanqueo" | "viaje_material" | "reporte_mecanico";
  entidadId: string;
  fotos: File[];
  firmaOperador?: Blob | null;
  firmaReceptor?: Blob | null;
};

// La Edge Function 'subir-adjunto' valida la sesión, sube a SharePoint (Graph) y crea la fila en `adjuntos`.
async function subir(e: Entrada, categoria: "foto" | "firma", archivo: Blob, nombre: string, rol?: string) {
  const fd = new FormData();
  fd.append("archivo", archivo, nombre);
  fd.append("entidad", e.entidad);
  fd.append("entidad_id", e.entidadId);
  fd.append("categoria", categoria);
  if (rol) fd.append("rol", rol);
  const { error } = await supabase.functions.invoke("subir-adjunto", { body: fd });
  if (error) throw error;
}

export async function subirAdjuntos(e: Entrada) {
  const tareas: Promise<void>[] = e.fotos.map((f, i) => subir(e, "foto", f, `foto-${i + 1}.jpg`));
  if (e.firmaOperador) tareas.push(subir(e, "firma", e.firmaOperador, "firma-operador.png", "operador"));
  if (e.firmaReceptor) tareas.push(subir(e, "firma", e.firmaReceptor, "firma-receptor.png", "receptor"));
  await Promise.all(tareas);
}