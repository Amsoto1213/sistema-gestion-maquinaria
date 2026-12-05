import { useQuery } from '@tanstack/react-query';
import type { Session } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';
import { supabase } from '../../lib/supabase';

/** La sesión de Auth: `undefined` mientras se lee del navegador. */
export function useSesion(): Session | null | undefined {
  const [sesion, setSesion] = useState<Session | null | undefined>(undefined);
  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setSesion(data.session));
    const { data } = supabase.auth.onAuthStateChange((_evento, s) => setSesion(s));
    return () => data.subscription.unsubscribe();
  }, []);
  return sesion;
}

/** Perfil de quien entró. RLS deja leer el propio. */
export function usePerfil(usuarioId: string | undefined) {
  return useQuery({
    queryKey: ['perfil', usuarioId],
    enabled: !!usuarioId,
    queryFn: async () => {
      const { data, error } = await supabase
        .from('perfiles')
        .select('id, nombre, usuario, rol, activo')
        .eq('id', usuarioId!)
        .maybeSingle();
      if (error) throw error;
      return data;
    },
  });
}
