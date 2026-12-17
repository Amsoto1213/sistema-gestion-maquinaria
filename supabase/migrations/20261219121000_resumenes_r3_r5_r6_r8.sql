-- =============================================================================
-- HU-30 (S6): resúmenes R3, R5, R6 y R8 sobre el componente genérico de HU-29
--
-- Misma firma que los demás: resumen_<clave>(desde, hasta, dia_inicio). Al
-- existir la función, ejecutar_resumen deja de devolver null para ese resumen.
-- Plazo de la firma (R6): parámetro `plazo_firma_dias` (2 días después de la
-- fecha del reporte; supuesto, editable).
-- =============================================================================

insert into public.parametros (clave, valor, descripcion) values
  ('plazo_firma_dias', '2'::jsonb, 'Días después de la fecha del reporte para la firma o el Vo.Bo. de la administradora (resumen R6)')
on conflict (clave) do nothing;

-- Días laborables (lun–sáb) del periodo, como rangos de tiempo de Colombia.
create function public.dias_laborables(p_desde date, p_hasta date)
returns table (dia date, rango tstzrange)
language sql immutable set search_path = public as $$
  select d::date, tstzrange(d::timestamp at time zone 'America/Bogota', (d + interval '1 day')::timestamp at time zone 'America/Bogota')
    from generate_series(p_desde, p_hasta, interval '1 day') d
   where extract(isodow from d) < 7
$$;

-- R3 · Cumplimiento por operador: de los días laborables en que tuvo máquina,
-- en cuántos envió preoperacional y en cuántos control diario.
create function public.resumen_r3_cumplimiento_operador(p_desde date, p_hasta date, p_dia_inicio int)
returns table (operador text, equipo text, dias_con_maquina int, dias_preoperacional int, pct_preoperacional numeric,
               dias_control int, pct_control numeric, le_falta boolean)
language sql stable set search_path = public as $$
  with esperados as (
    select a.perfil_id, d.dia
      from dias_laborables(p_desde, p_hasta) d
      join asignaciones a on a.equipo_id is not null and a.vigencia && d.rango
     group by a.perfil_id, d.dia),
  pre as (select operador_id, count(distinct fecha)::int n from preoperacionales
           where fecha between p_desde and p_hasta and estado <> 'anulado' group by operador_id),
  ctl as (select operador_id, count(distinct fecha)::int n from reportes_diarios
           where fecha between p_desde and p_hasta and estado <> 'anulado' group by operador_id),
  base as (
    select pf.nombre, pf.id, count(*)::int as dias,
           least(coalesce(pre.n, 0), count(*))::int as dpre, least(coalesce(ctl.n, 0), count(*))::int as dctl
      from esperados es
      join perfiles pf on pf.id = es.perfil_id
      left join pre on pre.operador_id = pf.id
      left join ctl on ctl.operador_id = pf.id
     group by pf.nombre, pf.id, pre.n, ctl.n)
  select b.nombre,
         (select e.codigo from asignaciones a join equipos e on e.id = a.equipo_id
           where a.perfil_id = b.id and a.vigencia @> now()),
         b.dias, b.dpre, round(b.dpre::numeric / b.dias, 3), b.dctl, round(b.dctl::numeric / b.dias, 3),
         b.dpre < b.dias or b.dctl < b.dias
    from base b
   order by (b.dpre::numeric + b.dctl) / (2 * b.dias), b.nombre
$$;

-- R5 · Semana por obra: horas, galones, viajes, m³ y novedades abiertas y cerradas.
create function public.resumen_r5_semana_obra(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, horas numeric, galones numeric, viajes int, m3 numeric, novedades_abiertas int, novedades_cerradas int)
language sql stable set search_path = public as $$
  select o.nombre,
         coalesce((select sum(greatest(r.trabajado, 0)) from reportes_diarios r
                    where r.obra_id = o.id and r.fecha between p_desde and p_hasta and r.estado <> 'anulado'), 0),
         coalesce((select sum(t.galones) from tanqueos t
                    where t.obra_id = o.id and t.fecha between p_desde and p_hasta and t.estado <> 'anulado'), 0),
         (select count(*)::int from viajes_material v
           where v.obra_id = o.id and v.fecha between p_desde and p_hasta and v.estado <> 'anulado'),
         coalesce((select sum(v.m3) from viajes_material v
                    where v.obra_id = o.id and v.fecha between p_desde and p_hasta and v.estado <> 'anulado'), 0),
         (select count(*)::int from novedades n join preoperacionales p on p.id = n.preoperacional_id
           where p.obra_id = o.id and fecha_local(n.abierta_en) between p_desde and p_hasta),
         (select count(*)::int from novedades n join preoperacionales p on p.id = n.preoperacional_id
           where p.obra_id = o.id and n.estado = 'cerrada' and fecha_local(n.cerrada_en) between p_desde and p_hasta)
    from obras o
   where o.activa
   order by o.nombre
$$;

-- R6 · Disciplina de Vo.Bo.: por obra, controles diarios sin firma o firmados
-- fuera de plazo, y preoperacionales sin Vo.Bo. o con Vo.Bo. tarde.
create function public.resumen_r6_disciplina_vobo(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, controles int, controles_sin_firma int, firmados_tarde int,
               preoperacionales int, sin_vobo int, vobo_tarde int, hay_atraso boolean)
language sql stable set search_path = public as $$
  with plazo as (select coalesce((param('plazo_firma_dias') #>> '{}')::int, 2) as dias),
  rd as (
    select r.obra_id, count(*)::int n,
           count(*) filter (where r.firmado_en is null)::int sin,
           count(*) filter (where r.firmado_en is not null and fecha_local(r.firmado_en) > r.fecha + (select dias from plazo))::int tarde
      from reportes_diarios r
     where r.fecha between p_desde and p_hasta and r.estado <> 'anulado'
     group by r.obra_id),
  po as (
    select p.obra_id, count(*)::int n,
           count(*) filter (where p.vobo_en is null)::int sin,
           count(*) filter (where p.vobo_en is not null and fecha_local(p.vobo_en) > p.fecha + (select dias from plazo))::int tarde
      from preoperacionales p
     where p.fecha between p_desde and p_hasta and p.estado <> 'anulado'
     group by p.obra_id)
  select coalesce(o.nombre, 'Sin obra'),
         coalesce(rd.n, 0), coalesce(rd.sin, 0), coalesce(rd.tarde, 0),
         coalesce(po.n, 0), coalesce(po.sin, 0), coalesce(po.tarde, 0),
         coalesce(rd.sin, 0) + coalesce(rd.tarde, 0) + coalesce(po.sin, 0) + coalesce(po.tarde, 0) > 0
    from rd full join po on po.obra_id = rd.obra_id
    left join obras o on o.id = coalesce(rd.obra_id, po.obra_id)
   order by coalesce(rd.sin, 0) + coalesce(po.sin, 0) desc, 1
$$;

-- R8 · Combustible despachado por obra y equipo, contra el periodo anterior del
-- mismo largo. Insumo para conciliar con el proveedor.
create function public.resumen_r8_combustible_despachado(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, equipo text, combustible text, tanqueos int, galones numeric, galones_anterior numeric,
               variacion numeric, costo numeric)
language sql stable set search_path = public as $$
  with act as (
    select t.obra_id, t.equipo_id, t.combustible, count(*)::int n, sum(t.galones) gal,
           sum(coalesce(t.valor_cop, round(t.galones * t.precio_galon))) costo
      from tanqueos t
     where t.fecha between p_desde and p_hasta and t.estado <> 'anulado'
     group by t.obra_id, t.equipo_id, t.combustible),
  ant as (
    select t.obra_id, t.equipo_id, t.combustible, sum(t.galones) gal
      from tanqueos t
     where t.fecha between p_desde - (p_hasta - p_desde + 1) and p_desde - 1 and t.estado <> 'anulado'
     group by t.obra_id, t.equipo_id, t.combustible)
  select coalesce(o.nombre, 'Sin obra'), e.codigo,
         case a.combustible::text when 'gasolina' then 'Gasolina' else 'ACPM' end,
         a.n, a.gal, p.gal,
         case when p.gal > 0 then round(a.gal / p.gal - 1, 3) end,
         a.costo
    from act a
    join equipos e on e.id = a.equipo_id
    left join obras o on o.id = a.obra_id
    left join ant p on p.obra_id is not distinct from a.obra_id and p.equipo_id = a.equipo_id and p.combustible = a.combustible
   order by 1, a.gal desc, e.codigo
$$;

-- Columnas para el panel; arrancan activos ----------------------------------------------
update public.resumenes set activo = true, columnas = '[
  {"campo": "operador", "titulo": "Operador", "formato": "texto"},
  {"campo": "equipo", "titulo": "Máquina hoy", "formato": "texto"},
  {"campo": "dias_con_maquina", "titulo": "Días con máquina", "formato": "numero"},
  {"campo": "dias_preoperacional", "titulo": "Con preoperacional", "formato": "numero"},
  {"campo": "pct_preoperacional", "titulo": "% preoperacional", "formato": "porcentaje"},
  {"campo": "dias_control", "titulo": "Con control diario", "formato": "numero"},
  {"campo": "pct_control", "titulo": "% control diario", "formato": "porcentaje"},
  {"campo": "le_falta", "titulo": "Le faltan reportes", "formato": "alerta"}]'::jsonb
 where clave = 'r3_cumplimiento_operador';
update public.resumenes set activo = true, columnas = '[
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "horas", "titulo": "Horas", "formato": "decimal", "total": true},
  {"campo": "galones", "titulo": "Galones", "formato": "decimal", "total": true},
  {"campo": "viajes", "titulo": "Viajes", "formato": "numero", "total": true},
  {"campo": "m3", "titulo": "m³", "formato": "decimal", "total": true},
  {"campo": "novedades_abiertas", "titulo": "Novedades abiertas", "formato": "numero", "total": true},
  {"campo": "novedades_cerradas", "titulo": "Novedades cerradas", "formato": "numero", "total": true}]'::jsonb
 where clave = 'r5_semana_obra';
update public.resumenes set activo = true, columnas = '[
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "controles", "titulo": "Controles diarios", "formato": "numero", "total": true},
  {"campo": "controles_sin_firma", "titulo": "Sin firma", "formato": "numero", "total": true},
  {"campo": "firmados_tarde", "titulo": "Firmados tarde", "formato": "numero", "total": true},
  {"campo": "preoperacionales", "titulo": "Preoperacionales", "formato": "numero", "total": true},
  {"campo": "sin_vobo", "titulo": "Sin Vo.Bo.", "formato": "numero", "total": true},
  {"campo": "vobo_tarde", "titulo": "Vo.Bo. tarde", "formato": "numero", "total": true},
  {"campo": "hay_atraso", "titulo": "Con atraso", "formato": "alerta"}]'::jsonb
 where clave = 'r6_disciplina_vobo';
update public.resumenes set activo = true, columnas = '[
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "equipo", "titulo": "Equipo", "formato": "texto"},
  {"campo": "combustible", "titulo": "Combustible", "formato": "texto"},
  {"campo": "tanqueos", "titulo": "Tanqueos", "formato": "numero", "total": true},
  {"campo": "galones", "titulo": "Galones", "formato": "decimal", "total": true},
  {"campo": "galones_anterior", "titulo": "Periodo anterior", "formato": "decimal"},
  {"campo": "variacion", "titulo": "Variación", "formato": "porcentaje"},
  {"campo": "costo", "titulo": "Costo", "formato": "pesos", "total": true}]'::jsonb
 where clave = 'r8_combustible_despachado';
