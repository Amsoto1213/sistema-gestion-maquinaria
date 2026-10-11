-- =============================================================================
-- 0900 · Tareas programadas y Realtime (solo donde existen: Supabase)
-- =============================================================================

-- Novedades RESTR. vencidas: cada 15 minutos.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('novedades-vencidas', '*/15 * * * *', 'select public.marcar_novedades_vencidas()');
  else
    raise notice 'pg_cron no disponible: se omite la programación (entorno local de pruebas)';
  end if;
end $$;

-- El panel escucha alertas, preoperacionales y solicitudes en tiempo real.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.alertas, public.preoperacionales,
                                                 public.solicitudes_combustible;
  end if;
end $$;
