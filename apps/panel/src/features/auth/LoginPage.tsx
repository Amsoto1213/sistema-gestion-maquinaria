import { zodResolver } from '@hookform/resolvers/zod';
import { useForm } from 'react-hook-form';
import { Navigate, useNavigate } from 'react-router';
import { z } from 'zod';
import { DOMINIO_USUARIOS, supabase } from '../../lib/supabase';
import { MarcaHyn } from '../marca/MarcaHyn';
import { correoSintetico, normalizarUsuario } from './correo';
import { useSesion } from './sesion';

const esquema = z.object({
  usuario: z
    .string()
    .transform((u) => normalizarUsuario(u) ?? '')
    .pipe(z.string().min(1, 'Usuario inválido: letras minúsculas, números, punto o guion.')),
  clave: z.string().min(1, 'Escriba la clave.'),
});

type Entrada = z.input<typeof esquema>;
type Datos = z.output<typeof esquema>;

export function LoginPage() {
  const sesion = useSesion();
  const navegar = useNavigate();
  const {
    register,
    handleSubmit,
    setError,
    formState: { errors, isSubmitting },
  } = useForm<Entrada, unknown, Datos>({ resolver: zodResolver(esquema) });

  if (sesion) return <Navigate to="/" replace />;

  const entrar = handleSubmit(async ({ usuario, clave }) => {
    const { error } = await supabase.auth.signInWithPassword({
      email: correoSintetico(usuario, DOMINIO_USUARIOS),
      password: clave,
    });
    if (error) {
      setError('root', {
        message: error.status === 400 ? 'Usuario o clave incorrectos.' : 'No se pudo entrar. Revise la conexión.',
      });
      return;
    }
    navegar('/', { replace: true });
  });

  return (
    <main className="flex min-h-screen items-center justify-center bg-marino p-4">
      <form onSubmit={entrar} className="franja-marca w-full max-w-sm border-t-4 bg-white p-8 shadow-lg" noValidate>
        <h1 className="text-2xl font-semibold">
          <MarcaHyn grande />
        </h1>
        <p className="mt-2 mb-6 text-slate-500">Panel de la administradora</p>

        <label className="block text-sm font-medium" htmlFor="usuario">Usuario</label>
        <input
          id="usuario"
          autoComplete="username"
          autoCapitalize="none"
          {...register('usuario')}
          className="mt-1 w-full rounded-md border border-slate-300 px-3 py-2"
        />
        {errors.usuario && <p className="mt-1 text-sm text-red-600">{errors.usuario.message}</p>}

        <label className="mt-4 block text-sm font-medium" htmlFor="clave">Clave</label>
        <input
          id="clave"
          type="password"
          autoComplete="current-password"
          {...register('clave')}
          className="mt-1 w-full rounded-md border border-slate-300 px-3 py-2"
        />
        {errors.clave && <p className="mt-1 text-sm text-red-600">{errors.clave.message}</p>}

        {errors.root && <p className="mt-4 text-sm text-red-600">{errors.root.message}</p>}

        <button
          type="submit"
          disabled={isSubmitting}
          className="mt-6 w-full rounded-md bg-indigo-700 py-2 font-medium text-white hover:bg-indigo-600 disabled:opacity-60"
        >
          {isSubmitting ? 'Entrando…' : 'Entrar'}
        </button>
      </form>
    </main>
  );
}
