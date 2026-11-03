import { createClient } from '@supabase/supabase-js';
import type { Database } from './database.types';

// Valores públicos por entorno (Vercel: Preview → dev, Production → prod).
// La clave publicable no es secreta: la protege RLS. Nunca la service role
// key aquí (CLAUDE.md).
const url = import.meta.env.VITE_SUPABASE_URL;
const clavePublicable = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY;

if (!url || !clavePublicable) {
  throw new Error('Faltan VITE_SUPABASE_URL y VITE_SUPABASE_PUBLISHABLE_KEY (ver apps/panel/README.md).');
}

export const supabase = createClient<Database>(url, clavePublicable);

/** Debe coincidir con el parámetro `dominio_usuarios` de la base. */
export const DOMINIO_USUARIOS = import.meta.env.VITE_DOMINIO_USUARIOS || 'hyn.local';
