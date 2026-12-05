// adjunto-url (HU-27): URL temporal para ver una foto o firma en el panel.
// La base nunca guarda URLs de descarga; esta función firma una por 10 min.
// GET ?id=<adjuntos.id>  Authorization: Bearer <sesión>. RLS decide si la
// persona puede ver el adjunto (el suyo o, la administradora, todos).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { BUCKET, CORS, json } from '../_compartido/http.ts';

const URL_SUPABASE = Deno.env.get('SUPABASE_URL')!;
const CLAVE_ANON = Deno.env.get('SUPABASE_ANON_KEY')!;
const CLAVE_SERVICIO = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const DURACION_S = 600;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  const id = new URL(req.url).searchParams.get('id');
  if (!id) return json({ error: 'falta id' }, 400);

  const comoPersona = createClient(URL_SUPABASE, CLAVE_ANON, {
    global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
  });
  const { data: adjunto, error } = await comoPersona
    .from('adjuntos')
    .select('proveedor, ruta_storage, mime')
    .eq('id', id)
    .maybeSingle();
  if (error) return json({ error: 'sesión inválida' }, 401);
  if (!adjunto) return json({ error: 'no existe o no tiene permiso' }, 404);

  if (adjunto.proveedor !== 'supabase' || !adjunto.ruta_storage) {
    return json({ error: 'proveedor aún no soportado' }, 501);
  }
  const servicio = createClient(URL_SUPABASE, CLAVE_SERVICIO);
  const { data, error: errorUrl } = await servicio.storage.from(BUCKET).createSignedUrl(adjunto.ruta_storage, DURACION_S);
  if (errorUrl) return json({ error: 'no se pudo generar la URL' }, 502);
  return json({ url: data.signedUrl, mime: adjunto.mime, vence_en_s: DURACION_S });
});
