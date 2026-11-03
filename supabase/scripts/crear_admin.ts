// Crea la administradora (rol admin, sin asignación) para entrar al panel
// (HU-21). Parche hasta HU-02, la gestión de usuarios desde el panel (S6).
//
// Mismo login que el campo: usuario sin correo, Auth recibe usuario@hyn.local
// (CLAUDE.md, regla 6). Se puede repetir: si el usuario ya existe no le cambia
// la clave (para eso, cambiar_clave.ts) y no convierte en admin a alguien de
// campo.
//
// Uso (desde supabase/scripts/, con `npm install` hecho):
//   SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=... \
//   node --experimental-strip-types crear_admin.ts --usuario admin --nombre "Nombre Apellido" [--clave Abc12345] [--dry-run]
import { parseArgs } from 'node:util';
import { createClient } from '@supabase/supabase-js';
import { generarClave, validarClave } from './importar_maestro_lib.ts';

const { values } = parseArgs({
  options: {
    usuario: { type: 'string' },
    nombre: { type: 'string' },
    clave: { type: 'string' },
    dominio: { type: 'string', default: 'hyn.local' },
    'dry-run': { type: 'boolean', default: false },
  },
});

function salir(mensaje: string): never {
  console.error(mensaje);
  process.exit(1);
}

const usuario = values.usuario?.trim().toLowerCase();
if (!usuario) salir('Falta --usuario');
if (!/^[a-z0-9._-]{3,30}$/.test(usuario)) salir('Usuario inválido: 3 a 30 letras minúsculas, números, punto, guion.');
const nombre = values.nombre?.trim();
if (!nombre) salir('Falta --nombre');
const url = process.env.SUPABASE_URL ?? salir('Falta SUPABASE_URL');
const llave = process.env.SUPABASE_SERVICE_ROLE_KEY ?? salir('Falta SUPABASE_SERVICE_ROLE_KEY');

const clave = values.clave ?? generarClave();
const errorClave = validarClave(clave);
if (errorClave) salir(errorClave);

const correo = `${usuario}@${values.dominio}`;
const db = createClient(url, llave, { auth: { persistSession: false } });

const { data: perfil, error } = await db
  .from('perfiles')
  .select('id, nombre, rol, activo')
  .eq('usuario', usuario)
  .maybeSingle();
if (error) salir(`No pude buscar el usuario: ${error.message}`);
if (perfil && perfil.rol !== 'admin') {
  salir(`"${usuario}" ya existe con rol ${perfil.rol}: no se convierte en admin. Use otro usuario.`);
}
if (perfil) {
  console.log(`Ya existe: ${perfil.nombre} (${usuario}, admin${perfil.activo ? '' : ', DESACTIVADA'}). No se cambió nada.`);
  console.log('Para ponerle otra clave: cambiar_clave.ts --usuario ' + usuario);
  process.exit(0);
}

if (values['dry-run']) {
  console.log(`--dry-run: se crearía ${nombre} (${usuario}, admin, ${correo}). No se escribió nada.`);
  process.exit(0);
}

// Puede existir en Auth sin perfil (un intento anterior que falló a medias).
let id: string | undefined;
for (let pagina = 1; !id; pagina++) {
  const { data, error: e } = await db.auth.admin.listUsers({ page: pagina, perPage: 200 });
  if (e) salir(`No pude listar usuarios: ${e.message}`);
  id = data.users.find((u) => u.email?.toLowerCase() === correo)?.id;
  if (data.users.length < 200) break;
}
let claveNueva = false;
if (!id) {
  const { data, error: e } = await db.auth.admin.createUser({ email: correo, password: clave, email_confirm: true });
  if (e) salir(`No pude crear el usuario: ${e.message}`);
  id = data.user.id;
  claveNueva = true;
}

const { error: errorPerfil } = await db.from('perfiles').insert({ id, usuario, nombre, rol: 'admin' });
if (errorPerfil) salir(`Usuario de Auth creado, pero no el perfil: ${errorPerfil.message}. Vuelva a correr el script.`);

console.log(`Administradora creada: ${nombre} (${usuario}).`);
if (claveNueva) {
  console.log(`Clave: ${clave}`);
  console.log('Se muestra una sola vez; no la guarde en ningún archivo del repo.');
} else {
  console.log('Ya existía en Auth: se conservó su clave. Para cambiarla: cambiar_clave.ts');
}
