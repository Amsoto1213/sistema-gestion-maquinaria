import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { useOutletContext } from 'react-router';
import { Lista } from '../marco/Lista';
import { traerObras } from '../catalogos/catalogos';
import { traerEquipos } from '../equipos/equipos';
import { FilaClic } from '../marco/Fila';
import {
  cambiarAcceso,
  crearPersona,
  darPermisoTanqueo,
  ETIQUETA_ROL,
  filtrarPersonas,
  guardarDatos,
  maquinasParaPermiso,
  ponerClaveNueva,
  quitarPermisoTanqueo,
  ROLES_CON_OBRA,
  sugerirUsuario,
  traerPersonas,
  type Persona,
  type Rol,
} from './usuarios';

const entrada = 'w-full rounded-md border border-slate-300 px-2 py-1 text-sm';
const botonPrincipal = 'w-32 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40';
const botonSecundario = 'shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50';
const ROLES = Object.keys(ETIQUETA_ROL) as Rol[];

type ClaveEntregar = { nombre: string; usuario: string; clave: string; aviso?: string | null };

/** La clave se ve solo aquí, hasta que la administradora la cierra. No se guarda en ningún lado. */
function ClaveParaEntregar({ datos, cerrar }: { datos: ClaveEntregar; cerrar: () => void }) {
  const [copiada, setCopiada] = useState(false);
  return (
    <section className="rounded-lg border border-amber-300 bg-amber-50 p-4" role="status">
      <p className="text-sm text-amber-900">
        Entréguele estos datos a <strong>{datos.nombre}</strong>. Después de cerrar este aviso la clave no se puede volver
        a ver; si la pierde, póngale una nueva.
      </p>
      <div className="mt-3 flex flex-wrap items-center gap-6">
        <p className="text-sm">
          Usuario: <span className="font-mono text-lg font-semibold">{datos.usuario}</span>
        </p>
        <p className="text-sm">
          Clave: <span className="font-mono text-lg font-semibold tracking-wider">{datos.clave}</span>
        </p>
        <div className="ml-auto flex shrink-0 gap-2">
          <button
            type="button"
            className={`${botonSecundario} w-28`}
            onClick={() => {
              void navigator.clipboard?.writeText(`Usuario: ${datos.usuario}\nClave: ${datos.clave}`);
              setCopiada(true);
            }}
          >
            {copiada ? 'Copiada' : 'Copiar'}
          </button>
          <button type="button" className={botonPrincipal} onClick={cerrar}>
            Ya la entregué
          </button>
        </div>
      </div>
      {datos.aviso && <p className="mt-2 text-sm text-red-700">{datos.aviso}</p>}
    </section>
  );
}

function FormularioNueva({ alCrear, cancelar }: { alCrear: (c: ClaveEntregar) => void; cancelar: () => void }) {
  const obras = useQuery({ queryKey: ['catalogo-obras'], queryFn: traerObras });
  const [f, setF] = useState({ nombre: '', usuario: '', cedula: '', telefono: '', rol: 'operador' as Rol, obra_id: '', clave: '' });
  const [usuarioTocado, setUsuarioTocado] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const conObra = ROLES_CON_OBRA.includes(f.rol);
  const m = useMutation({
    mutationFn: () => crearPersona({ ...f, obra_id: conObra ? f.obra_id : '' }),
    onSuccess: (r) => alCrear({ nombre: f.nombre.trim(), usuario: r.usuario, clave: r.clave, aviso: r.aviso }),
    onError: (e) => setError(e instanceof Error ? e.message : 'No se pudo crear.'),
  });
  const poner = (campo: keyof typeof f, valor: string) => {
    setError(null);
    setF((v) => ({
      ...v,
      [campo]: valor,
      ...(campo === 'nombre' && !usuarioTocado ? { usuario: sugerirUsuario(valor) } : {}),
    }));
  };

  return (
    <section className="rounded-lg bg-white p-5 shadow-sm">
      <h2 className="text-base font-semibold">Nueva persona</h2>
      <div className="mt-3 grid gap-3 sm:grid-cols-2">
        <label className="text-sm">
          Nombre completo
          <input className={entrada} value={f.nombre} onChange={(e) => poner('nombre', e.target.value)} />
        </label>
        <label className="text-sm">
          Usuario para entrar
          <input
            className={`${entrada} font-mono`}
            value={f.usuario}
            onChange={(e) => {
              setUsuarioTocado(true);
              poner('usuario', e.target.value.toLowerCase());
            }}
          />
        </label>
        <label className="text-sm">
          Cédula
          <input className={entrada} value={f.cedula} onChange={(e) => poner('cedula', e.target.value)} />
        </label>
        <label className="text-sm">
          Teléfono
          <input className={entrada} value={f.telefono} onChange={(e) => poner('telefono', e.target.value)} />
        </label>
        <label className="text-sm">
          Clave
          <input
            className={`${entrada} font-mono`}
            value={f.clave}
            placeholder="Vacía: el sistema genera una"
            onChange={(e) => poner('clave', e.target.value)}
          />
        </label>
        <label className="text-sm">
          Rol
          <Lista className={entrada} value={f.rol} onChange={(e) => poner('rol', e.target.value)}>
            {ROLES.map((r) => (
              <option key={r} value={r}>
                {ETIQUETA_ROL[r]}
              </option>
            ))}
          </Lista>
        </label>
        {conObra && (
          <label className="text-sm">
            Obra donde trabaja
            <Lista className={entrada} value={f.obra_id} onChange={(e) => poner('obra_id', e.target.value)}>
              <option value="">Escoja la obra</option>
              {(obras.data ?? [])
                .filter((o) => o.activa)
                .map((o) => (
                  <option key={o.id} value={o.id}>
                    {o.nombre}
                  </option>
                ))}
            </Lista>
          </label>
        )}
      </div>
      <p className="mt-2 text-xs text-slate-500">
        Al operador y al conductor se les asigna la máquina en la obra de la máquina; aquí no se escoge obra para ellos.
      </p>
      <div className="mt-4 flex justify-end gap-2">
        <button type="button" className={botonSecundario} onClick={cancelar}>
          Cancelar
        </button>
        <button type="button" className={botonPrincipal} disabled={m.isPending} onClick={() => m.mutate()}>
          {m.isPending ? 'Creando' : 'Crear'}
        </button>
      </div>
      {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
    </section>
  );
}

type Que = 'editar' | 'clave' | 'tanqueo' | 'acceso';
type Abierto = { id: string; que: Que } | null;

const fecha = new Intl.DateTimeFormat('es-CO', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'America/Bogota' });

/** HU-31: máquinas que la persona puede tanquear (una o varias), con fecha de fin opcional. */
function PermisosTanqueo({ p, recargar }: { p: Persona; recargar: () => void }) {
  const equipos = useQuery({ queryKey: ['equipos'], queryFn: traerEquipos });
  const [buscar, setBuscar] = useState('');
  const [elegidas, setElegidas] = useState<Set<string>>(new Set());
  const [hasta, setHasta] = useState('');
  const [error, setError] = useState<string | null>(null);
  const fallo = (e: unknown) => setError(e instanceof Error ? e.message : 'No se pudo guardar.');
  const dar = useMutation({
    mutationFn: () => darPermisoTanqueo(p.id, [...elegidas], hasta),
    onSuccess: () => (setElegidas(new Set()), setHasta(''), setBuscar(''), recargar()),
    onError: fallo,
  });
  const quitar = useMutation({ mutationFn: quitarPermisoTanqueo, onSuccess: recargar, onError: fallo });
  const libres = maquinasParaPermiso(equipos.data ?? [], p.permisos, buscar);
  const alternarMaquina = (id: string) => {
    setError(null);
    setElegidas((antes) => {
      const nuevo = new Set(antes);
      if (nuevo.has(id)) nuevo.delete(id);
      else nuevo.add(id);
      return nuevo;
    });
  };

  return (
    <div className="space-y-3">
      <p className="text-sm">
        {p.rol === 'combustible'
          ? `${p.nombre} tanquea todas las máquinas de su obra${p.obra ? ` (${p.obra})` : ''}. Aquí se le agregan máquinas de otras obras.`
          : `${p.nombre} verá la pestaña Tanquear en el celular con estas máquinas, estén en la obra que estén.`}{' '}
        Un tanqueo de otra máquina llega a revisar, igual que si se tanquea su propia máquina.
      </p>
      {p.permisos.length === 0 ? (
        <p className="text-sm text-slate-500">No tiene permiso para tanquear ninguna máquina.</p>
      ) : (
        <ul className="divide-y rounded-md border bg-white">
          {p.permisos.map((pt) => (
            <li key={pt.id} className="flex items-center gap-2 px-3 py-1.5 text-sm">
              <span className="font-mono font-medium">{pt.equipo}</span>
              {pt.equipo === p.equipo && <span className="text-xs text-amber-700">su propia máquina: llega a revisar</span>}
              <span className="text-xs text-slate-500">{pt.hasta ? `hasta el ${fecha.format(new Date(pt.hasta))}` : 'sin fecha de fin'}</span>
              <button
                type="button"
                className={`${botonSecundario} ml-auto w-24`}
                disabled={quitar.isPending}
                onClick={() => (setError(null), quitar.mutate(pt.id))}
              >
                Quitar
              </button>
            </li>
          ))}
        </ul>
      )}
      <div className="space-y-2">
        <input
          aria-label="Buscar máquina"
          className={`${entrada} w-72`}
          placeholder="Buscar máquina por código, tipo, placa u obra"
          value={buscar}
          onChange={(e) => setBuscar(e.target.value)}
        />
        <div className="max-h-56 overflow-y-auto rounded-md border bg-white">
          {equipos.isLoading ? (
            <p className="px-3 py-2 text-sm text-slate-500">Cargando máquinas…</p>
          ) : libres.length === 0 ? (
            <p className="px-3 py-2 text-sm text-slate-500">No hay más máquinas para escoger.</p>
          ) : (
            <ul className="divide-y">
              {libres.map((e) => (
                <li key={e.id}>
                  <label className="flex cursor-pointer items-center gap-2 px-3 py-1.5 text-sm hover:bg-indigo-50">
                    <input type="checkbox" checked={elegidas.has(e.id)} onChange={() => alternarMaquina(e.id)} />
                    <span className="w-20 font-mono font-medium">{e.codigo}</span>
                    <span className="flex-1">{e.tipoNombre}{e.placa ? ` · ${e.placa}` : ''}</span>
                    <span className="text-xs text-slate-500">{e.obra ?? 'Sin obra fija'}</span>
                  </label>
                </li>
              ))}
            </ul>
          )}
        </div>
      </div>
      <div className="flex flex-wrap items-end gap-2">
        <label className="text-sm">
          Hasta (opcional)
          <input aria-label="Hasta" type="date" className={`${entrada} w-44`} value={hasta} onChange={(e) => (setError(null), setHasta(e.target.value))} />
        </label>
        <button type="button" className={`${botonPrincipal} ml-auto w-44`} disabled={dar.isPending || elegidas.size === 0} onClick={() => dar.mutate()}>
          {dar.isPending ? 'Guardando' : `Dar permiso${elegidas.size > 0 ? ` (${elegidas.size})` : ''}`}
        </button>
      </div>
      {error && <p className="text-right text-sm text-red-600">{error}</p>}
    </div>
  );
}

function FilaPersona({
  p,
  esYo,
  abierto,
  abrir,
  alClave,
}: {
  p: Persona;
  esYo: boolean;
  abierto: Abierto;
  abrir: (a: Abierto) => void;
  alClave: (c: ClaveEntregar) => void;
}) {
  const cliente = useQueryClient();
  const [datos, setDatos] = useState({ nombre: p.nombre, cedula: p.cedula ?? '', telefono: p.telefono ?? '', rol: p.rol });
  const [clave, setClave] = useState('');
  const [error, setError] = useState<string | null>(null);
  const recargar = () => void cliente.invalidateQueries({ queryKey: ['personas'] });
  const fallo = (e: unknown) => setError(e instanceof Error ? e.message : 'No se pudo hacer el cambio.');

  const editar = useMutation({ mutationFn: () => guardarDatos(p.id, datos), onSuccess: () => (abrir(null), recargar()), onError: fallo });
  const nuevaClave = useMutation({
    mutationFn: () => ponerClaveNueva(p.id, clave),
    onSuccess: (r) => {
      abrir(null);
      setClave('');
      alClave({ nombre: p.nombre, usuario: r.usuario, clave: r.clave });
    },
    onError: fallo,
  });
  const acceso = useMutation({ mutationFn: () => cambiarAcceso(p.id, !p.activo), onSuccess: () => (abrir(null), recargar()), onError: fallo });
  const aqui = abierto?.id === p.id ? abierto.que : null;
  const alternar = (que: Que) => {
    setError(null);
    abrir(aqui === que ? null : { id: p.id, que });
  };

  return (
    <>
      <FilaClic
        abierta={aqui !== null}
        alAbrir={() => (aqui ? abrir(null) : alternar('editar'))}
        className={`border-b ${p.activo ? '' : 'text-slate-400'}`}
      >
        <td className="py-2 pr-3 pl-3">
          {p.nombre}
          {esYo && <span className="ml-2 text-xs text-slate-400">(usted)</span>}
        </td>
        <td className="py-2 pr-3 font-mono">{p.usuario}</td>
        <td className="py-2 pr-3">{ETIQUETA_ROL[p.rol]}</td>
        <td className="py-2 pr-3">
          {[p.equipo, p.obra].filter(Boolean).join(' · ') || '—'}
          {p.permisos.length > 0 && (
            <span className="block text-xs text-slate-500">Tanquea: {p.permisos.map((x) => x.equipo).join(', ')}</span>
          )}
        </td>
        <td className="py-2 pr-3">{p.activo ? 'Activa' : 'Desactivada'}</td>
        <td className="py-2">
          <div className="flex justify-end gap-1">
            <button type="button" className={`${botonSecundario} w-20`} onClick={() => alternar('editar')}>
              Editar
            </button>
            <button type="button" className={`${botonSecundario} w-28`} disabled={!p.activo} onClick={() => alternar('clave')}>
              Nueva clave
            </button>
            <button type="button" className={`${botonSecundario} w-24`} disabled={!p.activo || p.rol === 'admin'} onClick={() => alternar('tanqueo')}>
              Tanqueo
            </button>
            <button type="button" className={`${botonSecundario} w-28`} disabled={esYo} onClick={() => alternar('acceso')}>
              {p.activo ? 'Desactivar' : 'Activar'}
            </button>
          </div>
        </td>
      </FilaClic>
      {aqui && (
        <tr className="border-b bg-slate-50">
          <td colSpan={6} className="p-3">
            {aqui === 'editar' && (
              <div className="grid gap-2 sm:grid-cols-4">
                <input aria-label="Nombre" className={entrada} value={datos.nombre} onChange={(e) => setDatos({ ...datos, nombre: e.target.value })} />
                <input aria-label="Cédula" className={entrada} placeholder="Cédula" value={datos.cedula} onChange={(e) => setDatos({ ...datos, cedula: e.target.value })} />
                <input aria-label="Teléfono" className={entrada} placeholder="Teléfono" value={datos.telefono} onChange={(e) => setDatos({ ...datos, telefono: e.target.value })} />
                <Lista aria-label="Rol" className={entrada} value={datos.rol} disabled={esYo} onChange={(e) => setDatos({ ...datos, rol: e.target.value as Rol })}>
                  {ROLES.map((r) => (
                    <option key={r} value={r}>
                      {ETIQUETA_ROL[r]}
                    </option>
                  ))}
                </Lista>
                <div className="flex justify-end sm:col-span-4">
                  <button type="button" className={botonPrincipal} disabled={editar.isPending} onClick={() => editar.mutate()}>
                    {editar.isPending ? 'Guardando' : 'Guardar'}
                  </button>
                </div>
              </div>
            )}
            {aqui === 'clave' && (
              <div className="flex items-center gap-2">
                <input
                  aria-label="Clave nueva"
                  className={`${entrada} max-w-xs font-mono`}
                  placeholder="Vacía: el sistema genera una"
                  value={clave}
                  onChange={(e) => (setError(null), setClave(e.target.value))}
                />
                <p className="text-xs text-slate-500">La clave anterior deja de servir al instante.</p>
                <button type="button" className={`${botonPrincipal} ml-auto`} disabled={nuevaClave.isPending} onClick={() => nuevaClave.mutate()}>
                  {nuevaClave.isPending ? 'Poniendo' : 'Poner clave'}
                </button>
              </div>
            )}
            {aqui === 'tanqueo' && <PermisosTanqueo p={p} recargar={recargar} />}
            {aqui === 'acceso' && (
              <div className="flex items-center gap-2">
                <p className="text-sm">
                  {p.activo
                    ? `${p.nombre} no podrá entrar, su máquina u obra queda libre y pierde los permisos de tanqueo. Lo que ya reportó no se borra.`
                    : `${p.nombre} podrá volver a entrar con su clave. Asígnele máquina u obra de nuevo.`}
                </p>
                <button type="button" className={`${botonPrincipal} ml-auto`} disabled={acceso.isPending} onClick={() => acceso.mutate()}>
                  {acceso.isPending ? 'Guardando' : p.activo ? 'Desactivar' : 'Activar'}
                </button>
              </div>
            )}
            {error && <p className="mt-2 text-right text-sm text-red-600">{error}</p>}
          </td>
        </tr>
      )}
    </>
  );
}

/** HU-02 y HU-03: la administradora crea, edita, desactiva y pone clave nueva a cualquier persona. */
export function UsuariosPage() {
  const yo = useOutletContext<{ id: string }>();
  const cliente = useQueryClient();
  const personas = useQuery({ queryKey: ['personas'], queryFn: traerPersonas });
  const [texto, setTexto] = useState('');
  const [rol, setRol] = useState<Rol | ''>('');
  const [verInactivas, setVerInactivas] = useState(false);
  const [nueva, setNueva] = useState(false);
  const [clave, setClave] = useState<ClaveEntregar | null>(null);
  const [abierto, setAbierto] = useState<Abierto>(null);

  const lista = personas.data ? filtrarPersonas(personas.data, texto, rol, verInactivas) : [];

  return (
    <main className="mx-auto max-w-6xl space-y-4 p-6">
      {clave && <ClaveParaEntregar datos={clave} cerrar={() => setClave(null)} />}
      {nueva && (
        <FormularioNueva
          cancelar={() => setNueva(false)}
          alCrear={(c) => {
            setNueva(false);
            setClave(c);
            void cliente.invalidateQueries({ queryKey: ['personas'] });
          }}
        />
      )}
      <section className="rounded-lg bg-white p-5 shadow-sm">
        <div className="flex flex-wrap items-end gap-3">
          <div className="flex flex-1 flex-wrap items-end gap-3">
            <label className="text-sm">
              Buscar
              <input className={`${entrada} w-64`} placeholder="Nombre, usuario, cédula o máquina" value={texto} onChange={(e) => setTexto(e.target.value)} />
            </label>
            <label className="text-sm">
              Rol
              <Lista className={entrada} value={rol} onChange={(e) => setRol(e.target.value as Rol | '')}>
                <option value="">Todos</option>
                {ROLES.map((r) => (
                  <option key={r} value={r}>
                    {ETIQUETA_ROL[r]}
                  </option>
                ))}
              </Lista>
            </label>
            <label className="flex items-center gap-2 pb-1 text-sm">
              <input type="checkbox" checked={verInactivas} onChange={(e) => setVerInactivas(e.target.checked)} />
              Ver desactivadas
            </label>
          </div>
          <div className="shrink-0">
            <button type="button" className={`${botonPrincipal} w-36`} disabled={nueva} onClick={() => setNueva(true)}>
              Nueva persona
            </button>
          </div>
        </div>

        {personas.isPending ? (
          <p className="mt-4 text-sm text-slate-500">Cargando…</p>
        ) : personas.isError ? (
          <p className="mt-4 text-sm text-red-600">No se pudieron cargar las personas. Revise la conexión.</p>
        ) : (
          <table className="mt-4 w-full text-sm">
            <thead className="border-b text-left text-xs text-slate-500">
              <tr>
                <th className="py-2 pr-3 pl-3 font-medium">Nombre</th>
                <th className="py-2 pr-3 font-medium">Usuario</th>
                <th className="py-2 pr-3 font-medium">Rol</th>
                <th className="py-2 pr-3 font-medium">Máquina · obra</th>
                <th className="py-2 pr-3 font-medium">Estado</th>
                <th className="py-2" />
              </tr>
            </thead>
            <tbody>
              {lista.map((p) => (
                <FilaPersona key={p.id} p={p} esYo={p.id === yo.id} abierto={abierto} abrir={setAbierto} alClave={setClave} />
              ))}
            </tbody>
          </table>
        )}
        {personas.data && lista.length === 0 && <p className="mt-4 text-sm text-slate-500">Nadie coincide con la búsqueda.</p>}
        <p className="mt-4 text-xs text-slate-500">
          Las claves no se pueden ver: Supabase las guarda cifradas. Si alguien la olvida, toque Nueva clave.
        </p>
      </section>
    </main>
  );
}
