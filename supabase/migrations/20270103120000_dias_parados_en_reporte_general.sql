-- =============================================================================
-- S8 (decisión de Amilcar, 24-dic-2026): el Reporte general cuenta los controles
-- que faltan igual que Reportes. Los domingos y el día de hoy los quita el panel;
-- los días enteros con la máquina parada los dice esta función.
-- =============================================================================

-- [{equipo, fecha}]: de lunes a sábado, hasta ayer, los días enteros con la máquina parada.
create function public.dias_parados(p_equipos text[], p_desde date, p_hasta date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then raise exception 'Solo la administradora' using errcode = '42501'; end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object('equipo', e.codigo, 'fecha', d.dia) order by e.codigo, d.dia), '[]')
      from equipos e, dias_laborables(p_desde, least(p_hasta, fecha_local(now()) - 1)) d
     where e.codigo = any (p_equipos) and equipo_parado(e.id, d.rango));
end $$;
grant execute on function public.dias_parados(text[], date, date) to authenticated;
