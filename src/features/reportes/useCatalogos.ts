import { useEffect } from "react";
import { useQuery } from "@tanstack/react-query";
import { supabase } from "../../lib/supabase";
import type { EquipoConKm } from "../../lib/equipos";

export type Obra = { id: string; nombre: string; direccion: string | null };

// Mismas consultas (y misma caché) que usa el formulario de trabajo diario.
export function useCatalogos(userId: string) {
  const { data: equipos = [] } = useQuery({
    queryKey: ["equipos"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("equipos")
        .select("id,codigo,nombre,marca,linea,placa,no_serie,obra_id,operador_habitual_id,horometro_actual,km_actual,tipos_equipo(nombre,medicion)")
        .eq("activo", true)
        .order("codigo");
      if (error) throw error;
      return data as unknown as EquipoConKm[];
    },
  });

  const { data: obras = [] } = useQuery({
    queryKey: ["obras"],
    queryFn: async () => {
      const { data, error } = await supabase.from("obras").select("id,nombre,direccion").eq("activa", true).order("nombre");
      if (error) throw error;
      return data as Obra[];
    },
  });

  const { data: perfil } = useQuery({
    queryKey: ["perfil", userId],
    queryFn: async () => {
      const { data, error } = await supabase.from("perfiles").select("nombre_completo").eq("id", userId).single();
      if (error) throw error;
      return data;
    },
  });

  return { equipos, obras, perfil };
}

// Si el operador tiene exactamente un equipo asignado, se selecciona solo.
export function useAutoSeleccion(
  equipos: EquipoConKm[],
  userId: string,
  equipo: EquipoConKm | null,
  elegir: (e: EquipoConKm) => void
) {
  const propios = equipos.filter((e) => e.operador_habitual_id === userId);
  useEffect(() => {
    if (!equipo && propios.length === 1) elegir(propios[0]);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [equipo, propios.length]);
}
