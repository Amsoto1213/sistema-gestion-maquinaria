// Pone una clave nueva a un usuario de campo (parche hasta HU-03, el
// restablecimiento desde el panel de la administradora en S6).
//
// Los correos son sintéticos (usuario@hyn.local) y no reciben mensajes, así que
// "recuperar por correo" no sirve: la clave se fija con la Admin API.
//
// Uso (desde supabase/scripts/, con `npm install` hecho):
//   SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=... \
//   node --experimental-strip-types cambiar_clave.ts --usuario fredy [--clave Abc12345] [--dry-run]
//
// Sin --clave genera una de 8 caracteres legibles. La clave se muestra UNA vez en
// la terminal y no se guarda en ningún archivo. La service role key solo vive en
// el entorno de esta ejecución (CLAUDE.md: nunca en apps/ ni en Git).
import { parseArgs } from 'node:util';
import { createClient } from '@supabase/supabase-js';
import { generarClave, validarClave } from './importar_maestro_lib.ts';

const { values } = parseArgs({
  options: {
    usuario: { type: 'string' },
    clave: { type: 'string' },
    'dry-run': { type: 'boolean', default: false },
  },
});

function salir(mensaje: string): never {
  console.error(mensaje);
  process.exit(1);
}

const usuario = values.usuario?.trim().toLowerCase();
if (!usuario) salir('Falta --usuario');
const url = process.env.SUPABASE_URL ?? salir('Falta SUPABASE_URL');
const llave = process.env.SUPABASE_SERVICE_ROLE_KEY ?? salir('Falta SUPABASE_SERVICE_ROLE_KEY');

const clave = values.clave ?? generarClave();
const errorClave = validarClave(clave);
if (errorClave) salir(errorClave);

const db = createClient(url, llave, { auth: { persistSession: false } });

const { data: perfil, error } = await db
  .from('perfiles')
  .select('id, nombre, rol, activo')
  .eq('usuario', usuario)
  .maybeSingle();
if (error) salir(`No pude buscar el usuario: ${error.message}`);
if (!perfil) salir(`No existe el usuario "${usuario}".`);
if (!perfil.activo) salir(`El usuario "${usuario}" está desactivado: no se le cambia la clave.`);

if (values['dry-run']) {
  console.log(`--dry-run: se le cambiaría la clave a ${perfil.nombre} (${usuario}, ${perfil.rol}). No se escribió nada.`);
  process.exit(0);
}

const { error: errorAuth } = await db.auth.admin.updateUserById(perfil.id, { password: clave });
if (errorAuth) salir(`No pude cambiar la clave: ${errorAuth.message}`);

// Que quede marcado para cambiarla al entrar (la app lo usará con HU-03).
const { error: errorPerfil } = await db.from('perfiles').update({ debe_cambiar_clave: true }).eq('id', perfil.id);
if (errorPerfil) console.warn(`Clave cambiada, pero no pude marcar debe_cambiar_clave: ${errorPerfil.message}`);

console.log(`Clave nueva de ${perfil.nombre} (${usuario}): ${clave}`);
console.log('Se muestra una sola vez; entréguesela en persona.');
