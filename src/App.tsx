import "@fontsource-variable/archivo/wdth.css";
import { useEffect, useState, type FormEvent } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import type { Session } from "@supabase/supabase-js";
import { supabase } from "./lib/supabase";
import { ControlDiarioForm } from "./features/reportes/ControlDiarioForm";
import { TanqueoForm } from "./features/reportes/TanqueoForm";
import { ViajeMaterialForm } from "./features/reportes/ViajeMaterialForm";
import { Campo, btnPrimario, inputCls } from "./features/reportes/ui";

const queryClient = new QueryClient();

const VISTAS = [
  { id: "diario", titulo: "Control de trabajo diario", corto: "Trabajo diario" },
  { id: "combustible", titulo: "Control de combustible", corto: "Combustible" },
  { id: "materiales", titulo: "Suministro de materiales", corto: "Materiales" },
] as const;
type VistaId = (typeof VISTAS)[number]["id"];
const DOMINIO_USUARIOS = import.meta.env.VITE_DOMINIO_USUARIOS as string | undefined;

// Los operadores escriben solo su usuario (ej. "orlando.cerpa"); Supabase Auth exige un correo,
// así que internamente se arma usuario@DOMINIO_USUARIOS. Un admin puede escribir su correo completo.
function aCorreo(entrada: string) {
  const u = entrada.trim().toLowerCase();
  return u.includes("@") ? u : `${u}@${DOMINIO_USUARIOS}`;
}

function Login() {
  const [usuario, setUsuario] = useState("");
  const [clave, setClave] = useState("");
  const [error, setError] = useState<string | null>(null);

  async function entrar(e: FormEvent) {
    e.preventDefault();
    setError(null);
    if (!usuario.includes("@") && !DOMINIO_USUARIOS) {
      setError("Falta VITE_DOMINIO_USUARIOS en el archivo .env");
      return;
    }
    const { error } = await supabase.auth.signInWithPassword({ email: aCorreo(usuario), password: clave });
    if (error) {
      setError(error.message === "Invalid login credentials" ? "Usuario o contraseña incorrectos." : error.message);
    }
  }

  return (
    <form onSubmit={entrar} className="mx-auto mt-2 grid max-w-xl gap-4 bg-white p-4">
      <Campo etiqueta="Usuario">
        <input
          className={inputCls}
          autoComplete="username"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
          value={usuario}
          onChange={(e) => setUsuario(e.target.value)}
        />
      </Campo>
      <Campo etiqueta="Contraseña" error={error ?? undefined}>
        <input
          type="password"
          autoComplete="current-password"
          className={inputCls}
          value={clave}
          onChange={(e) => setClave(e.target.value)}
        />
      </Campo>
      <button className={btnPrimario}>Entrar</button>
    </form>
  );
}

export default function App() {
  const [session, setSession] = useState<Session | null | undefined>(undefined);
  const [vista, setVista] = useState<VistaId>("diario");

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = supabase.auth.onAuthStateChange((_e, s) => setSession(s));
    return () => data.subscription.unsubscribe();
  }, []);

  if (session === undefined) return null;

  return (
    <QueryClientProvider client={queryClient}>
      <header>
        <div className="bg-white">
          <div className="mx-auto flex max-w-xl items-center gap-3 px-4 py-3">
            <img src="/marca-hn.png" alt="" className="h-12 w-auto" />
            <div className="grow leading-none">
              <p className="marca text-3xl text-tinta">H&amp;N</p>
              <p className="mt-1 text-[13px] font-bold tracking-[0.18em] text-naranja">CONSTRUCTORES</p>
            </div>
            {session && (
              <button onClick={() => supabase.auth.signOut()} className="h-10 px-2 text-sm font-semibold underline">
                Salir
              </button>
            )}
          </div>
        </div>
        <div className="bg-tinta">
          <div className="mx-auto max-w-xl bg-[linear-gradient(112deg,var(--color-tinta)_0_87%,var(--color-naranja)_87%_92%,var(--color-tinta)_92%_100%)]">
            <h1 className="marca px-4 py-3 text-xl text-white">
              {session ? VISTAS.find((v) => v.id === vista)!.titulo : "Acceso"}
            </h1>
          </div>
        </div>
      </header>
      {session ? (
        <>
          <nav aria-label="Formularios" className="mx-auto flex max-w-xl gap-2 overflow-x-auto px-4 pt-3">
            {VISTAS.map((v) => (
              <button
                key={v.id}
                type="button"
                onClick={() => setVista(v.id)}
                aria-current={vista === v.id ? "page" : undefined}
                className={`h-11 shrink-0 rounded-full px-4 text-[15px] font-semibold ${
                  vista === v.id ? "bg-tinta text-naranja" : "bg-white text-tinta"
                }`}
              >
                {v.corto}
              </button>
            ))}
          </nav>
          {vista === "diario" && <ControlDiarioForm session={session} />}
          {vista === "combustible" && <TanqueoForm session={session} />}
          {vista === "materiales" && <ViajeMaterialForm session={session} />}
        </>
      ) : (
        <Login />
      )}
    </QueryClientProvider>
  );
}