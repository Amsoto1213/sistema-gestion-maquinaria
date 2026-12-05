// subir-adjunto (HU-27): recibe una foto o firma del celular o del panel, la
// guarda en el almacenamiento de evidencias y la registra en `adjuntos`.
//
// Proveedor: hoy Supabase Storage (bucket privado `evidencias`). SharePoint
// (Microsoft Graph, Sites.Selected) entra cuando H&N entregue el acceso; la
// columna `proveedor` permite migrar sin rehacer el esquema (ADR-03).
//
// POST multipart/form-data: entidad, entidad_client_id, categoria, orden, archivo.
// Authorization: Bearer <sesión de la persona>. La base guarda la ruta, nunca
// una URL de descarga (CLAUDE.md, regla 5).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { rutaArchivo, validarSolicitud, type Solicitud } from '../_compartido/adjuntos.ts';
import { BUCKET, CORS, json } from '../_compartido/http.ts';

const URL_SUPABASE = Deno.env.get('SUPABASE_URL')!;
const CLAVE_ANON = Deno.env.get('SUPABASE_ANON_KEY')!;
const CLAVE_SERVICIO = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

// Tabla de la base por entidad, para hallar el equipo y el dueño si ya llegó.
const TABLA: Partial<Record<Solicitud['entidad'], { tabla: string; persona: string }>> = {
  preoperacional: { tabla: 'preoperacionales', persona: 'operador_id' },
  reporte_diario: { tabla: 'reportes_diarios', persona: 'operador_id' },
  tanqueo: { tabla: 'tanqueos', persona: 'despachado_por' },
  viaje_material: { tabla: 'viajes_material', persona: 'conductor_id' },
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ error: 'use POST' }, 405);

  const auth = req.headers.get('Authorization') ?? '';
  const comoPersona = createClient(URL_SUPABASE, CLAVE_ANON, { global: { headers: { Authorization: auth } } });
  const { data: usuario, error: errorUsuario } = await comoPersona.auth.getUser();
  if (errorUsuario || !usuario.user) return json({ error: 'sesión inválida' }, 401);
  const servicio = createClient(URL_SUPABASE, CLAVE_SERVICIO);

  const { data: perfil } = await servicio.from('perfiles').select('id, rol, activo').eq('id', usuario.user.id).maybeSingle();
  if (!perfil?.activo) return json({ error: 'usuario inactivo o sin perfil' }, 403);

  let form: FormData;
  try {
    form = await req.formData();
  } catch {
    return json({ error: 'se esperaba multipart/form-data' }, 400);
  }
  const archivo = form.get('archivo');
  if (!(archivo instanceof File)) return json({ error: 'falta el archivo' }, 400);
  const v = validarSolicitud({
    entidad: form.get('entidad') as string | null,
    entidadClientId: form.get('entidad_client_id') as string | null,
    categoria: form.get('categoria') as string | null,
    orden: form.get('orden') as string | null,
    mime: archivo.type,
    bytes: archivo.size,
  });
  if (!v.ok) return json({ error: v.error }, 400);
  const s = v.solicitud;

  // La firma de perfil es solo de la administradora.
  if (s.entidad === 'firma_perfil' && perfil.rol !== 'admin') return json({ error: 'solo la administradora guarda firma' }, 403);

  // Si el reporte ya llegó: que sea de esta persona (o la administradora), y su
  // equipo da la carpeta. Si aún no llegó (la foto puede llegar antes), el
  // equipo sale de la asignación vigente.
  let codigoEquipo: string | null = null;
  const destino = TABLA[s.entidad];
  if (destino) {
    const { data: fila } = await servicio
      .from(destino.tabla)
      .select(`${destino.persona}, equipo:equipos(codigo)`)
      .eq('client_id', s.entidadClientId)
      .maybeSingle();
    if (fila) {
      const dueño = (fila as unknown as Record<string, unknown>)[destino.persona];
      if (dueño !== perfil.id && perfil.rol !== 'admin') return json({ error: 'el reporte es de otra persona' }, 403);
      codigoEquipo = ((fila as unknown as { equipo?: { codigo?: string } }).equipo?.codigo) ?? null;
    }
  }
  if (!codigoEquipo && s.entidad !== 'firma_perfil') {
    // Vigente = desde <= ahora < hasta (o sin hasta), igual que `vigencia @> now()`.
    const ahora = new Date().toISOString();
    const { data: asig } = await servicio
      .from('asignaciones')
      .select('equipo:equipos(codigo)')
      .eq('perfil_id', perfil.id)
      .lte('desde', ahora)
      .or(`hasta.is.null,hasta.gt.${ahora}`)
      .limit(1)
      .maybeSingle();
    codigoEquipo = (asig as { equipo?: { codigo?: string } } | null)?.equipo?.codigo ?? null;
  }

  const ruta = rutaArchivo(s, codigoEquipo, new Date());
  const { error: errorSubida } = await servicio.storage
    .from(BUCKET)
    .upload(ruta, archivo, { contentType: s.mime, upsert: true });
  if (errorSubida) return json({ error: 'no se pudo guardar el archivo', detalle: errorSubida.message }, 502);

  const { data: adjunto, error: errorFila } = await servicio
    .from('adjuntos')
    .upsert(
      {
        entidad: s.entidad,
        entidad_client_id: s.entidadClientId,
        categoria: s.categoria,
        orden: s.orden,
        proveedor: 'supabase',
        ruta_storage: ruta,
        nombre_archivo: ruta.split('/').pop(),
        mime: s.mime,
        tamano_bytes: s.bytes,
        subido_por: perfil.id,
      },
      { onConflict: 'entidad,entidad_client_id,categoria,orden' },
    )
    .select('id')
    .single();
  if (errorFila) return json({ error: 'no se pudo registrar el adjunto', detalle: errorFila.message }, 500);

  // El celular borra su copia solo al recibir esta respuesta (CLAUDE.md, regla 4).
  return json({ id: adjunto.id, proveedor: 'supabase' });
});
