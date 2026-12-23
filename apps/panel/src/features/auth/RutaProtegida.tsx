import { Navigate, Outlet } from 'react-router';
import { supabase } from '../../lib/supabase';
import { usePerfil, useSesion } from './sesion';

/**
 * Solo la administradora pasa. Es comodidad, no seguridad: la que protege los
 * datos es RLS, que a otro rol solo le deja ver lo suyo.
 */
export function RutaProtegida() {
  const sesion = useSesion();
  const perfil = usePerfil(sesion?.user.id);

  if (sesion === undefined || (sesion && perfil.isPending)) {
    return <p className="p-8 text-slate-500">Cargando…</p>;
  }
  if (!sesion) return <Navigate to="/entrar" replace />;

  const esAdmin = perfil.data?.rol === 'admin' && perfil.data.activo;
  if (!esAdmin) {
    return (
      <main className="mx-auto max-w-md p-8 text-center">
        <h1 className="text-xl font-semibold">Este panel es solo para la administradora</h1>
        <p className="mt-2 text-slate-600">
          {perfil.isError ? 'No se pudo leer su perfil.' : 'Su usuario es de campo: use la app en el celular.'}
        </p>
        <button
          type="button"
          onClick={() => supabase.auth.signOut()}
          className="mt-6 rounded-md bg-indigo-700 not-disabled:hover:bg-indigo-500 px-4 py-2 text-white"
        >
          Salir
        </button>
      </main>
    );
  }
  return <Outlet context={perfil.data} />;
}
