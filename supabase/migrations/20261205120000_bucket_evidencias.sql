-- Bucket privado de evidencias (HU-27) ----------------------------------------------
-- Proveedor 'supabase' de adjuntos mientras no haya acceso a SharePoint (ADR de
-- adjuntos). Solo lo tocan las Edge Functions subir-adjunto y adjunto-url con la
-- service role, así que no lleva políticas sobre storage.objects: nadie lo lee ni
-- lo escribe directo desde el celular o el panel, y las fotos se ven con URL
-- firmada de 10 minutos que nunca se guarda en la base.
-- El tope (3 MB) y los tipos coinciden con _compartido/adjuntos.ts.
-- Guardado: en el CI la base es un Postgres sin el esquema storage.
do $$
begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('evidencias', 'evidencias', false, 3145728,
            array['image/jpeg', 'image/png', 'image/webp'])
    on conflict (id) do update
      set public = excluded.public,
          file_size_limit = excluded.file_size_limit,
          allowed_mime_types = excluded.allowed_mime_types;
  end if;
end
$$;
