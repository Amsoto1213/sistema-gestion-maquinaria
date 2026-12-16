import { createBrowserRouter, Navigate, RouterProvider } from 'react-router';
import { LoginPage } from './features/auth/LoginPage';
import { RutaProtegida } from './features/auth/RutaProtegida';
import { ObrasTarifasPage } from './features/catalogos/ObrasTarifasPage';
import { FirmaPage } from './features/firma/FirmaPage';
import { Marco } from './features/marco/Marco';
import { NovedadesPage } from './features/novedades/NovedadesPage';
import { ReportesPage } from './features/reportes/ReportesPage';

const rutas = createBrowserRouter([
  { path: '/entrar', element: <LoginPage /> },
  {
    element: <RutaProtegida />,
    children: [
      {
        element: <Marco />,
        children: [
          { path: '/', element: <ReportesPage /> },
          { path: '/novedades', element: <NovedadesPage /> },
          { path: '/obras', element: <ObrasTarifasPage /> },
          { path: '/firma', element: <FirmaPage /> },
        ],
      },
    ],
  },
  { path: '*', element: <Navigate to="/" replace /> },
]);

export function App() {
  return <RouterProvider router={rutas} />;
}
