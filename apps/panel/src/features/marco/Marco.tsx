import { NavLink, Outlet, useOutletContext } from 'react-router';
import { supabase } from '../../lib/supabase';
import { BandejaAlertas } from '../alertas/BandejaAlertas';
import { MarcaHyn } from '../marca/MarcaHyn';
import { SelectorTema } from '../tema/SelectorTema';

type Perfil = { id: string; nombre: string };

const enlace = ({ isActive }: { isActive: boolean }) =>
  `border-b-2 px-3 py-1 text-white ${isActive ? 'border-naranja font-medium' : 'rounded-md border-transparent opacity-80 hover:bg-marino-claro hover:opacity-100'}`;

/** Encabezado común del panel: secciones, alertas y salir. */
export function Marco() {
  const perfil = useOutletContext<Perfil>();
  return (
    <div className="min-h-screen bg-slate-50">
      <header className="flex flex-wrap items-center gap-4 franja-marca border-b-4 bg-marino px-6 py-3 text-white">
        <h1 className="text-lg font-semibold">
          <MarcaHyn />
        </h1>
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
          <span className="text-white">{perfil.nombre}</span>
          <SelectorTema />
          <button type="button" onClick={() => supabase.auth.signOut()} className="text-white underline-offset-4 hover:underline">
            Salir
          </button>
        </div>
      </header>
      <Outlet context={perfil} />
    </div>
  );
}
