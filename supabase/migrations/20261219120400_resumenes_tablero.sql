-- =============================================================================
-- HU-29 (S5): resúmenes que elige la administradora y corte de la semana
--
-- Un resumen = una fila en `resumenes` + una función
--   resumen_<clave>(p_desde date, p_hasta date, p_dia_inicio int) returns table (...)
-- El panel pide cualquiera con ejecutar_resumen(clave, desde, hasta, dia_inicio) y
-- lo pinta con un componente genérico según `columnas`:
--   [{campo, titulo, formato: texto|numero|decimal|pesos|porcentaje|fecha|alerta, total?: bool}]
-- Este sprint trae R1, R2, R4 y R7. R3, R5, R6 y R8 (HU-30) quedan en S6: sin su
-- función, ejecutar_resumen devuelve null y el panel dice que todavía no está.
-- =============================================================================

-- R1 · Flota por obra: estado actual de los equipos de cada obra activa.
create function public.resumen_r1_flota_por_obra(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, apto bigint, restringido bigint, no_apto bigint, varado_mant bigint, total bigint)
language sql stable set search_path = public as $$
  select o.nombre,
         count(*) filter (where e.estado = 'operativo'),
         count(*) filter (where e.estado = 'restringido'),
         count(*) filter (where e.estado = 'no_apto'),
         count(*) filter (where e.estado in ('varado', 'mantenimiento', 'fuera_servicio')),
         count(*)
    from obras o
    join ubicaciones_equipo u on u.obra_id = o.id and u.vigencia @> now()
    join equipos e on e.id = u.equipo_id and e.activo
   where o.activa
   group by o.nombre
   order by count(*) filter (where e.estado = 'no_apto') desc, o.nombre
$$;

-- R2 · Novedades abiertas: antigüedad y tipo; las que vencen en menos de 24 h resaltan.
create function public.resumen_r2_novedades_abiertas(p_desde date, p_hasta date, p_dia_inicio int)
returns table (equipo text, obra text, item text, tipo text, dias_abierta int, vence_en timestamptz, vence_pronto boolean)
language sql stable set search_path = public as $$
  select e.codigo, o.nombre, pi.texto,
         case when n.critico then 'Crítica (NO APTO)' else 'No crítica (RESTR.)' end,
         (fecha_local(now()) - fecha_local(n.abierta_en))::int,
         n.vence_en,
         n.vence_en is not null and n.vence_en < now() + interval '24 hours'
    from novedades n
    join equipos e on e.id = n.equipo_id
    join plantilla_items pi on pi.id = n.plantilla_item_id
    left join ubicaciones_equipo u on u.equipo_id = n.equipo_id and u.vigencia @> now()
    left join obras o on o.id = u.obra_id
   where n.estado = 'abierta'
   order by (n.vence_en is not null and n.vence_en < now() + interval '24 hours') desc, n.critico desc, n.abierta_en
$$;

-- R4 · Consumo por equipo, contra el periodo anterior del mismo largo.
create function public.resumen_r4_consumo_equipo(p_desde date, p_hasta date, p_dia_inicio int)
returns table (equipo text, tipo text, galones numeric, horas_km numeric, consumo numeric, unidad_consumo text,
               consumo_anterior numeric, variacion numeric, costo numeric)
language sql stable set search_path = public as $$
  with act as (select * from rendimiento_equipos(p_desde, p_hasta)),
       ant as (select * from rendimiento_equipos(p_desde - (p_hasta - p_desde + 1), p_desde - 1))
  select a.codigo, a.tipo_nombre, a.galones,
         case a.unidad when 'h' then a.horas when 'km' then a.km end,
         coalesce(a.gal_hora, a.km_gal, a.gal_dia),
         case a.unidad when 'h' then 'gal/h' when 'km' then 'km/gal' else 'gal/día' end,
         coalesce(p.gal_hora, p.km_gal, p.gal_dia),
         case when coalesce(p.gal_hora, p.km_gal, p.gal_dia) > 0
              then round(coalesce(a.gal_hora, a.km_gal, a.gal_dia) / coalesce(p.gal_hora, p.km_gal, p.gal_dia) - 1, 3) end,
         a.costo_combustible
    from act a
    left join ant p on p.equipo_id = a.equipo_id
   where a.galones > 0 or coalesce(p.galones, 0) > 0
   order by a.galones desc, a.codigo
$$;

-- R7 · Utilización: horas trabajadas / horas disponibles (lun–sáb × jornada).
create function public.resumen_r7_utilizacion(p_desde date, p_hasta date, p_dia_inicio int)
returns table (equipo text, tipo text, obra text, horas numeric, horas_disponibles numeric, utilizacion numeric, dias_standby int)
language sql stable set search_path = public as $$
  with disp as (
    select count(*) * coalesce((param('horas_jornada') #>> '{}')::numeric, 9) as horas
      from generate_series(p_desde, p_hasta, interval '1 day') d
     where extract(isodow from d) < 7)
  select r.codigo, r.tipo_nombre, r.obra, r.horas, disp.horas, r.utilizacion, r.dias_standby
    from rendimiento_equipos(p_desde, p_hasta) r, disp
   where r.unidad = 'h'
   order by r.utilizacion nulls last, r.codigo
$$;

-- Ejecutar cualquier resumen del catálogo -----------------------------------------------
create function public.ejecutar_resumen(p_clave text, p_desde date, p_hasta date, p_dia_inicio int default 1)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_funcion text;
  v_filas   jsonb;
begin
  if not es_admin() then raise exception 'Solo la administradora ve los resúmenes' using errcode = '42501'; end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde then
    raise exception 'Revise las fechas del periodo' using errcode = 'P0001';
  end if;
  select funcion into v_funcion from resumenes where clave = p_clave;
  if v_funcion is null then raise exception 'No existe el resumen %', p_clave using errcode = 'P0001'; end if;
  -- Sin función todavía (los de HU-30): null, y el panel lo dice.
  if to_regprocedure(format('public.%I(date, date, integer)', v_funcion)) is null then return null; end if;
  execute format('select coalesce(jsonb_agg(to_jsonb(r)), ''[]'') from public.%I($1, $2, $3) r', v_funcion)
    into v_filas using p_desde, p_hasta, p_dia_inicio;
  return v_filas;
end $$;

grant execute on function public.ejecutar_resumen(text, date, date, int) to authenticated;

-- Columnas de los cuatro resúmenes de este sprint; arrancan activos ----------------------
update public.resumenes set activo = true, columnas = '[
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "apto", "titulo": "Apto", "formato": "numero", "total": true},
  {"campo": "restringido", "titulo": "Restringido", "formato": "numero", "total": true},
  {"campo": "no_apto", "titulo": "No apto", "formato": "numero", "total": true},
  {"campo": "varado_mant", "titulo": "Varado o en taller", "formato": "numero", "total": true},
  {"campo": "total", "titulo": "Total", "formato": "numero", "total": true}]'::jsonb
 where clave = 'r1_flota_por_obra';
update public.resumenes set activo = true, columnas = '[
  {"campo": "equipo", "titulo": "Equipo", "formato": "texto"},
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "item", "titulo": "Ítem", "formato": "texto"},
  {"campo": "tipo", "titulo": "Tipo", "formato": "texto"},
  {"campo": "dias_abierta", "titulo": "Días abierta", "formato": "numero"},
  {"campo": "vence_en", "titulo": "Vence", "formato": "fecha"},
  {"campo": "vence_pronto", "titulo": "Vence en menos de 24 h", "formato": "alerta"}]'::jsonb
 where clave = 'r2_novedades_abiertas';
update public.resumenes set activo = true, columnas = '[
  {"campo": "equipo", "titulo": "Equipo", "formato": "texto"},
  {"campo": "tipo", "titulo": "Tipo", "formato": "texto"},
  {"campo": "galones", "titulo": "Galones", "formato": "decimal", "total": true},
  {"campo": "horas_km", "titulo": "Horas o km", "formato": "decimal"},
  {"campo": "consumo", "titulo": "Consumo", "formato": "decimal"},
  {"campo": "unidad_consumo", "titulo": "", "formato": "texto"},
  {"campo": "consumo_anterior", "titulo": "Periodo anterior", "formato": "decimal"},
  {"campo": "variacion", "titulo": "Variación", "formato": "porcentaje"},
  {"campo": "costo", "titulo": "Costo combustible", "formato": "pesos", "total": true}]'::jsonb
 where clave = 'r4_consumo_equipo';
update public.resumenes set activo = true, columnas = '[
  {"campo": "equipo", "titulo": "Equipo", "formato": "texto"},
  {"campo": "tipo", "titulo": "Tipo", "formato": "texto"},
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "horas", "titulo": "Horas trabajadas", "formato": "decimal", "total": true},
  {"campo": "horas_disponibles", "titulo": "Horas disponibles", "formato": "decimal", "total": true},
  {"campo": "utilizacion", "titulo": "Utilización", "formato": "porcentaje"},
  {"campo": "dias_standby", "titulo": "Días con standby", "formato": "numero", "total": true}]'::jsonb
 where clave = 'r7_utilizacion';
