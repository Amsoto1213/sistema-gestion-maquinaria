import { createBrowserRouter, Navigate, RouterProvider } from 'react-router';
import { LoginPage } from './features/auth/LoginPage';
import { RutaProtegida } from './features/auth/RutaProtegida';
import { ReportesPage } from './features/reportes/ReportesPage';

const rutas = createBrowserRouter([
  { path: '/entrar', element: <LoginPage /> },
  {
    element: <RutaProtegida />,
    children: [{ path: '/', element: <ReportesPage /> }],
  },
  { path: '*', element: <Navigate to="/" replace /> },
]);

export function App() {
  return <RouterProvider router={rutas} />;
}
