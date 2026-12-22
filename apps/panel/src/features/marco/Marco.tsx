import { NavLink, Outlet, useOutletContext } from 'react-router';
import { supabase } from '../../lib/supabase';
import { BandejaAlertas } from '../alertas/BandejaAlertas';
import { SelectorTema } from '../tema/SelectorTema';

type Perfil = { id: string; nombre: string };

const enlace = ({ isActive }: { isActive: boolean }) =>
  `rounded-md px-3 py-1 ${isActive ? 'bg-indigo-50 font-medium text-indigo-800' : 'text-slate-600 hover:bg-slate-100'}`;

/** Encabezado común del panel: secciones, alertas y salir. */
export function Marco() {
  const perfil = useOutletContext<Perfil>();
  return (
    <div className="min-h-screen bg-slate-50">
      <header className="flex flex-wrap items-center gap-4 border-b bg-white px-6 py-3">
        <h1 className="text-lg font-semibold">H&amp;N Maquinaria</h1>
        <nav className="flex gap-1 text-sm">
          <NavLink to="/" end className={enlace}>Hoy</NavLink>
          <NavLink to="/reportes" className={enlace}>Reportes</NavLink>
          <NavLink to="/general" className={enlace}>Reporte general</NavLink>
          <NavLink to="/cuentas" className={enlace}>Cuentas</NavLink>
          <NavLink to="/novedades" className={enlace}>Novedades</NavLink>
          <NavLink to="/rendimiento" className={enlace}>Rendimiento</NavLink>
          <NavLink to="/resumenes" className={enlace}>Resúmenes</NavLink>
          <NavLink to="/equipos" className={enlace}>Equipos</NavLink>
          <NavLink to="/obras" className={enlace}>Obras y tarifas</NavLink>
          <NavLink to="/formularios" className={enlace}>Formularios</NavLink>
          <NavLink to="/personas" className={enlace}>Personas</NavLink>
          <NavLink to="/firma" className={enlace}>Mi firma</NavLink>
        </nav>
        <div className="ml-auto flex items-center gap-4 text-sm">
          <BandejaAlertas perfilId={perfil.id} />
          <span className="text-slate-600">{perfil.nombre}</span>
          <SelectorTema />
          <button type="button" onClick={() => supabase.auth.signOut()} className="text-indigo-700 hover:underline">
            Salir
          </button>
        </div>
      </header>
      <Outlet context={perfil} />
    </div>
  );
}
