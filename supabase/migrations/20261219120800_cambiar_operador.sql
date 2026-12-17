-- =============================================================================
-- HU-06 (S6): la administradora asigna operadores a las máquinas desde el panel
--
-- Se asignan operadores a máquinas; la obra es la de la máquina (ubicaciones_equipo).
--   cambiar_operador(equipo, persona | null, desde)
--     persona = null deja la máquina sin operador desde esa fecha.
--     Si la persona manejaba otra máquina, esa queda sin operador (una asignación
--     vigente por persona y por equipo, restricción de la base).
--   historial_equipo(equipo): obras en que estuvo y quién la manejó, con fechas y
--     con quién hizo cada cambio, del más reciente al más viejo.
-- =============================================================================

create function public.cambiar_operador(p_equipo uuid, p_perfil uuid, p_desde timestamptz default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_desde  timestamptz := coalesce(p_desde, clock_timestamp());
  v_equipo equipos;
  v_perfil perfiles;
  v_actual asignaciones;
begin
  if not es_admin() then
    raise exception 'Solo la administradora asigna operadores' using errcode = '42501';
  end if;
  select * into v_equipo from equipos where id = p_equipo;
  if not found or not v_equipo.activo then
    raise exception 'La máquina no existe o está desactivada' using errcode = 'P0001';
  end if;
  if v_desde > clock_timestamp() + interval '1 minute' then
    raise exception 'La fecha no puede ser futura' using errcode = 'P0001';
  end if;
  if exists (select 1 from asignaciones where equipo_id = p_equipo and desde >= v_desde) then
    raise exception 'La máquina ya tiene un cambio de operador en esa fecha o después' using errcode = 'P0001';
  end if;
  select * into v_actual from asignaciones where equipo_id = p_equipo and vigencia @> v_desde;

  -- Sin operador
  if p_perfil is null then
    if v_actual.id is not null then
      update asignaciones set hasta = v_desde where id = v_actual.id;
    end if;
    return null;
  end if;

  select * into v_perfil from perfiles where id = p_perfil;
  if not found or not v_perfil.activo then
    raise exception 'Esa persona no existe o está desactivada' using errcode = 'P0001';
  end if;
  if v_perfil.rol not in ('operador', 'volquetero') then
    raise exception '% no maneja máquinas (su rol es %)', v_perfil.nombre, v_perfil.rol using errcode = 'P0001';
  end if;
  if v_actual.perfil_id = p_perfil then
    return v_actual.id;  -- ya la maneja
  end if;
  if obra_del_equipo(p_equipo, v_desde) is null then
    raise exception 'Ubique la máquina en una obra antes de asignarle operador' using errcode = 'P0001';
  end if;
  if exists (select 1 from asignaciones where perfil_id = p_perfil and desde >= v_desde) then
    raise exception '% ya tiene otra asignación en esa fecha o después', v_perfil.nombre using errcode = 'P0001';
  end if;
  return asignar(p_perfil, null, p_equipo, v_desde);
end $$;

create function public.historial_equipo(p_equipo uuid)
returns table (tipo text, detalle text, desde timestamptz, hasta timestamptz, hecho_por text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then
    raise exception 'Solo la administradora ve el historial' using errcode = '42501';
  end if;
  return query
    select 'obra'::text, o.nombre, u.desde, u.hasta, pc.nombre
      from ubicaciones_equipo u
      join obras o on o.id = u.obra_id
      left join perfiles pc on pc.id = u.creado_por
     where u.equipo_id = p_equipo
    union all
    select 'operador'::text, pf.nombre, a.desde, a.hasta, pc.nombre
      from asignaciones a
      join perfiles pf on pf.id = a.perfil_id
      left join perfiles pc on pc.id = a.creado_por
     where a.equipo_id = p_equipo
    order by 3 desc, 1;
end $$;

grant execute on function public.cambiar_operador(uuid, uuid, timestamptz),
                          public.historial_equipo(uuid) to authenticated;
