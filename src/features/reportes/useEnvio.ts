import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { supabase } from "../../lib/supabase";
import { adjuntosHabilitados, subirAdjuntos } from "../../lib/adjuntos";

type Tabla = "tanqueos" | "viajes_material";
type Entidad = "tanqueo" | "viaje_material";

// Inserta el reporte, sube las fotos y refresca los equipos (el reporte pudo asignar el equipo).
export function useEnvio(tabla: Tabla, entidad: Entidad) {
  const queryClient = useQueryClient();
  const [enviando, setEnviando] = useState(false);
  const [errorEnvio, setErrorEnvio] = useState<string | null>(null);
  const [resultado, setResultado] = useState<{ numero: number; advertencia: string | null } | null>(null);

  async function enviar(fila: Record<string, unknown>, fotos: File[]) {
    setEnviando(true);
    setErrorEnvio(null);

    const { data, error } = await supabase.from(tabla).insert(fila).select("id, numero").single();
    if (error) {
      setErrorEnvio(error.code === "23505" ? "Este reporte ya se envió." : error.message);
      queryClient.invalidateQueries({ queryKey: ["equipos"] });
      setEnviando(false);
      return;
    }

    let advertencia: string | null = null;
    if (fotos.length > 0) {
      if (!adjuntosHabilitados) {
        advertencia = "Las fotos todavía no se guardan: falta activar la subida a SharePoint.";
      } else {
        try {
          await subirAdjuntos({ entidad, entidadId: data.id, fotos });
        } catch {
          advertencia = "El reporte se envió, pero no se pudieron subir las fotos.";
        }
      }
    }

    await queryClient.invalidateQueries({ queryKey: ["equipos"] });
    setResultado({ numero: data.numero, advertencia });
    setEnviando(false);
  }

  function reiniciar() {
    setResultado(null);
    setErrorEnvio(null);
  }

  return { enviando, errorEnvio, resultado, enviar, reiniciar };
}
