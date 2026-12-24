import { createBrowserRouter, Navigate, RouterProvider } from 'react-router';
import { LoginPage } from './features/auth/LoginPage';
import { RutaProtegida } from './features/auth/RutaProtegida';
import { ObrasTarifasPage } from './features/catalogos/ObrasTarifasPage';
import { FormulariosPage } from './features/formularios/FormulariosPage';
import { EquiposPage } from './features/equipos/EquiposPage';
import { GeneralPage } from './features/general/GeneralPage';
import { HoyPage } from './features/hoy/HoyPage';
import { CuentaPage } from './features/cobros/CuentaPage';
import { CuentasPage } from './features/cobros/CuentasPage';
import { NuevaCuentaPage } from './features/cobros/NuevaCuentaPage';
import { FirmaPage } from './features/firma/FirmaPage';
import { Marco } from './features/marco/Marco';
import { PantallaError } from './features/marco/PantallaError';
import { NovedadesPage } from './features/novedades/NovedadesPage';
import { RendimientoPage } from './features/rendimiento/RendimientoPage';
import { ResumenesPage } from './features/resumenes/ResumenesPage';
import { ReportesPage } from './features/reportes/ReportesPage';
import { UsuariosPage } from './features/usuarios/UsuariosPage';

const rutas = createBrowserRouter([
  { path: '/entrar', element: <LoginPage />, errorElement: <PantallaError /> },
  {
    element: <RutaProtegida />,
    errorElement: <PantallaError />,
    children: [
      {
        element: <Marco />,
        children: [
          {
            // Si una pantalla falla, el menú sigue ahí para ir a otra.
            errorElement: <PantallaError />,
            children: [
              { path: '/', element: <HoyPage /> },
              { path: '/reportes', element: <ReportesPage /> },
              { path: '/general', element: <GeneralPage /> },
              { path: '/cuentas', element: <CuentasPage /> },
              { path: '/cuentas/nueva', element: <NuevaCuentaPage /> },
              { path: '/cuentas/:id', element: <CuentaPage /> },
              { path: '/novedades', element: <NovedadesPage /> },
              { path: '/rendimiento', element: <RendimientoPage /> },
              { path: '/resumenes', element: <ResumenesPage /> },
              { path: '/equipos', element: <EquiposPage /> },
              { path: '/obras', element: <ObrasTarifasPage /> },
              { path: '/formularios', element: <FormulariosPage /> },
              { path: '/personas', element: <UsuariosPage /> },
              { path: '/firma', element: <FirmaPage /> },
            ],
          },
        ],
      },
    ],
  },
  { path: '*', element: <Navigate to="/" replace /> },
]);

export function App() {
  return <RouterProvider router={rutas} />;
}
