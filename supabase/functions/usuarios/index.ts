// usuarios (HU-02, HU-03): la administradora crea personas, las desactiva o
// activa y les pone una clave nueva desde el panel.
//
// POST JSON { accion: 'crear' | 'nueva_clave' | 'desactivar' | 'activar', ... }
// Authorization: Bearer <sesión de la administradora>.
//
// Auth guarda las claves cifradas: nadie puede verlas después. La clave nueva
// se devuelve UNA vez en la respuesta para que ella la entregue en persona, y
// no se guarda en ninguna tabla ni en el registro. La service role key solo
// vive aquí (CLAUDE.md).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { CORS, json } from '../_compartido/http.ts';
import { generarClave, validarSolicitud } from '../_compartido/usuarios.ts';

const URL_SUPABASE = Deno.env.get('SUPABASE_URL')!;
const CLAVE_ANON = Deno.env.get('SUPABASE_ANON_KEY')!;
const CLAVE_SERVICIO = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const BLOQUEO = '876000h'; // ~100 años: desactivado hasta que ella lo active

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ error: 'método no permitido' }, 405);

  // 1. Quien llama debe ser la administradora activa.
  const comoPersona = createClient(URL_SUPABASE, CLAVE_ANON, {
    global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
  });
  const { data: sesion } = await comoPersona.auth.getUser();
  if (!sesion.user) return json({ error: 'Sesión vencida. Vuelva a entrar.' }, 401);
  const servicio = createClient(URL_SUPABASE, CLAVE_SERVICIO, { auth: { persistSession: false } });
  const { data: yo } = await servicio.from('perfiles').select('rol, activo').eq('id', sesion.user.id).maybeSingle();
  if (!yo || yo.rol !== 'admin' || !yo.activo) return json({ error: 'Solo la administradora maneja usuarios.' }, 403);

  // 2. Qué pide.
  let cuerpo: unknown;
  try {
    cuerpo = await req.json();
  } catch {
    return json({ error: 'Solicitud vacía.' }, 400);
  }
  const v = validarSolicitud(cuerpo);
  if (!v.ok) return json({ error: v.error }, 400);
  const s = v.solicitud;

  if (s.accion === 'crear') {
    const { data: existe } = await servicio.from('perfiles').select('id').eq('usuario', s.usuario).maybeSingle();
    if (existe) return json({ error: `Ya existe el usuario "${s.usuario}".` }, 409);
    if (s.cedula) {
      const { data: otra } = await servicio.from('perfiles').select('usuario').eq('cedula', s.cedula).maybeSingle();
      if (otra) return json({ error: `Esa cédula ya es del usuario "${otra.usuario}".` }, 409);
    }
    const { data: param } = await servicio.from('parametros').select('valor').eq('clave', 'dominio_usuarios').maybeSingle();
    const dominio = typeof param?.valor === 'string' ? param.valor : 'hyn.local';
    const clave = s.clave ?? generarClave();

    const { data: creado, error: errorAuth } = await servicio.auth.admin.createUser({
      email: `${s.usuario}@${dominio}`,
      password: clave,
      email_confirm: true,
    });
    if (errorAuth || !creado.user) return json({ error: 'No se pudo crear el acceso. Intente con otro usuario.' }, 502);
    const id = creado.user.id;

    const { error: errorPerfil } = await servicio.from('perfiles').insert({
      id,
      usuario: s.usuario,
      nombre: s.nombre,
      cedula: s.cedula,
      telefono: s.telefono,
      rol: s.rol,
      debe_cambiar_clave: false, // la clave la fija la administradora (HU-03)
    });
    if (errorPerfil) {
      await servicio.auth.admin.deleteUser(id); // sin perfil no sirve: no dejar el acceso suelto
      return json({ error: 'No se pudo guardar la persona.' }, 502);
    }

    // El encargado de combustible y el mecánico quedan en su obra, sin máquina.
    // Con la sesión de ella: asignar() exige que sea la administradora.
    let aviso: string | null = null;
    if (s.obraId) {
      const { error: errorAsig } = await comoPersona.rpc('asignar', { p_perfil: id, p_obra: s.obraId });
      if (errorAsig) aviso = 'La persona quedó creada, pero sin obra. Asígnela de nuevo.';
    }
    return json({ perfil_id: id, usuario: s.usuario, clave, aviso });
  }

  // nueva_clave, desactivar, activar
  if (s.perfilId === sesion.user.id && s.accion === 'desactivar') {
    return json({ error: 'No puede desactivarse a usted misma.' }, 400);
  }
  const { data: persona } = await servicio.from('perfiles').select('id, usuario, activo').eq('id', s.perfilId).maybeSingle();
  if (!persona) return json({ error: 'No existe esa persona.' }, 404);

  if (s.accion === 'nueva_clave') {
    if (!persona.activo) return json({ error: 'Está desactivada: actívela primero.' }, 400);
    const clave = s.clave ?? generarClave();
    const { error } = await servicio.auth.admin.updateUserById(persona.id, { password: clave });
    if (error) return json({ error: 'No se pudo cambiar la clave.' }, 502);
    await servicio.from('perfiles').update({ debe_cambiar_clave: false }).eq('id', persona.id);
    return json({ perfil_id: persona.id, usuario: persona.usuario, clave });
  }

  const activar = s.accion === 'activar';
  const { error: errorBan } = await servicio.auth.admin.updateUserById(persona.id, { ban_duration: activar ? 'none' : BLOQUEO });
  if (errorBan) return json({ error: 'No se pudo cambiar el acceso.' }, 502);
  const { error: errorPerfil } = await servicio.from('perfiles').update({ activo: activar }).eq('id', persona.id);
  if (errorPerfil) return json({ error: 'No se pudo guardar el cambio.' }, 502);
  if (!activar) {
    // Suelta su máquina u obra y sus permisos de tanqueo desde ahora; lo que reportó se queda (no se borra historial).
    const ahora = new Date().toISOString();
    await servicio.from('asignaciones').update({ hasta: ahora }).eq('perfil_id', persona.id).is('hasta', null);
    await servicio.from('permisos_tanqueo').update({ hasta: ahora }).eq('perfil_id', persona.id).is('hasta', null);
  }
  return json({ perfil_id: persona.id, activo: activar });
});
