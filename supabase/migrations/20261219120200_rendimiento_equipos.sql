-- =============================================================================
-- HU-24 (S5): rendimiento por equipo y periodo
--
-- Nadie llena estos números: salen de los reportes.
--   horas     = suma de lo trabajado en los controles diarios (final - inicial)
--   galones   = suma de los tanqueos
--   gal/h     = galones / horas del periodo (promedio: un tanqueo no cae el día
--               de las horas que cubre, por eso con periodos cortos salta)
--   km/gal    = km del periodo (mayor - menor lectura) / galones   (volquetas y vehículos)
--   gal/día   = galones / días laborables del periodo               (menores sin horómetro)
--   costo     = valor de cada tanqueo, o galones × precio del galón
--   costo/h   = costo / horas; al lado, el valor hora que cobra H&N (tarifas_equipo)
--   utilización = horas / (días laborables lun-sáb × horas_jornada)
-- Los reportes anulados no cuentan; los que están a revisar sí, y se cuentan aparte.
-- La obra de cada cifra es la del reporte (la de la máquina ese día).
-- =============================================================================

insert into public.parametros (clave, valor, descripcion) values
  ('horas_jornada', '9'::jsonb, 'Horas de una jornada, para la utilización de la flota (rendimiento)')
on conflict (clave) do nothing;

create function public.rendimiento_equipos(p_desde date, p_hasta date, p_obra uuid default null)
returns table (
  equipo_id          uuid,
  codigo             text,
  tipo               text,
  tipo_nombre        text,
  clase              public.clase_equipo,
  unidad             public.unidad_lectura,
  obra               text,
  horas              numeric,
  dias_reportados    integer,
  dias_standby       integer,
  dias_novedad       integer,
  tanqueos           integer,
  galones            numeric,
  galones_sin_costo  numeric,
  costo_combustible  numeric,
  km                 numeric,
  gal_hora           numeric,
  km_gal             numeric,
  gal_dia            numeric,
  costo_hora         numeric,
  costo_km           numeric,
  tarifa_hora        numeric,
  valor_cobrado      numeric,
  utilizacion        numeric,
  viajes             integer,
  m3                 numeric,
  ciclo_min          numeric,
  a_revisar          integer
)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_jornada numeric := coalesce((param('horas_jornada') #>> '{}')::numeric, 9);
  v_dias    integer;
begin
  if not es_admin() then raise exception 'Solo la administradora ve el rendimiento' using errcode = '42501'; end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde then
    raise exception 'Revise las fechas del periodo' using errcode = 'P0001';
  end if;
  if p_hasta - p_desde > 400 then
    raise exception 'El periodo es muy largo (máximo un año)' using errcode = 'P0001';
  end if;
  select count(*) into v_dias from generate_series(p_desde, p_hasta, interval '1 day') d
   where extract(isodow from d) < 7;

  return query
  with
  rd as (
    select r.equipo_id,
           sum(greatest(r.trabajado, 0)) as horas,
           count(distinct r.fecha)::int as dias,
           count(distinct r.fecha) filter (where r.hubo_standby)::int as standby,
           count(distinct r.fecha) filter (where cardinality(r.novedades) > 0)::int as novedad,
           count(*) filter (where r.estado = 'a_revisar')::int as revisar,
           max(r.lectura_final) as lect_max, min(coalesce(r.lectura_inicial, r.lectura_final)) as lect_min
      from reportes_diarios r
     where r.fecha between p_desde and p_hasta and r.estado <> 'anulado'
       and (p_obra is null or r.obra_id = p_obra)
     group by r.equipo_id),
  tq as (
    select t.equipo_id,
           count(*)::int as n,
           sum(t.galones) as galones,
           sum(t.galones) filter (where t.valor_cop is null and t.precio_galon is null) as sin_costo,
           sum(coalesce(t.valor_cop, round(t.galones * t.precio_galon))) as costo,
           count(*) filter (where t.estado = 'a_revisar')::int as revisar,
           max(t.lectura) as lect_max, min(t.lectura) as lect_min
      from tanqueos t
     where t.fecha between p_desde and p_hasta and t.estado <> 'anulado'
       and (p_obra is null or t.obra_id = p_obra)
     group by t.equipo_id),
  po as (
    select p.equipo_id, max(p.lectura_inicial) as lect_max, min(p.lectura_inicial) as lect_min
      from preoperacionales p
     where p.fecha between p_desde and p_hasta and p.estado <> 'anulado'
       and (p_obra is null or p.obra_id = p_obra)
     group by p.equipo_id),
  vj as (
    select v.equipo_id,
           count(*)::int as n,
           sum(v.m3) as m3,
           avg(extract(epoch from v.hora_descargue - v.hora_cargue) / 60)
             filter (where v.hora_descargue > v.hora_cargue) as ciclo,
           count(*) filter (where v.estado = 'a_revisar')::int as revisar
      from viajes_material v
     where v.fecha between p_desde and p_hasta and v.estado <> 'anulado'
       and (p_obra is null or v.obra_id = p_obra)
     group by v.equipo_id),
  base as (
    select e.id, e.codigo, e.tipo, te.nombre as tipo_nombre, te.clase, e.unidad,
           (select o.nombre from ubicaciones_equipo u join obras o on o.id = u.obra_id
             where u.equipo_id = e.id and u.vigencia @> now()) as obra,
           coalesce(rd.horas, 0) as horas,
           coalesce(rd.dias, 0) as dias, coalesce(rd.standby, 0) as standby, coalesce(rd.novedad, 0) as novedad,
           coalesce(tq.n, 0) as tanqueos, coalesce(tq.galones, 0) as galones,
           coalesce(tq.sin_costo, 0) as sin_costo, coalesce(tq.costo, 0) as costo,
           case when e.unidad = 'km' then
             greatest(rd.lect_max, tq.lect_max, po.lect_max) - least(rd.lect_min, tq.lect_min, po.lect_min) end as km,
           tf.tarifa_hora,
           coalesce(vj.n, 0) as viajes, coalesce(vj.m3, 0) as m3, vj.ciclo,
           coalesce(rd.revisar, 0) + coalesce(tq.revisar, 0) + coalesce(vj.revisar, 0) as revisar,
           e.activo,
           (rd.equipo_id is not null or tq.equipo_id is not null or vj.equipo_id is not null) as con_datos,
           exists (select 1 from ubicaciones_equipo u where u.equipo_id = e.id and u.obra_id = p_obra
                     and u.vigencia @> now()) as en_obra
      from equipos e
      join tipos_equipo te on te.codigo = e.tipo
      left join rd on rd.equipo_id = e.id
      left join tq on tq.equipo_id = e.id
      left join po on po.equipo_id = e.id
      left join vj on vj.equipo_id = e.id
      left join tarifas_equipo tf on tf.equipo_id = e.id)
  select b.id, b.codigo, b.tipo, b.tipo_nombre, b.clase, b.unidad, b.obra,
         b.horas, b.dias, b.standby, b.novedad, b.tanqueos, b.galones, b.sin_costo, b.costo, b.km,
         case when b.unidad = 'h' and b.horas > 0 and b.galones > 0 then round(b.galones / b.horas, 2) end,
         case when b.unidad = 'km' and b.km > 0 and b.galones > 0 then round(b.km / b.galones, 2) end,
         case when b.unidad = 'ninguna' and b.galones > 0 and v_dias > 0 then round(b.galones / v_dias, 2) end,
         case when b.unidad = 'h' and b.horas > 0 and b.costo > 0 then round(b.costo / b.horas) end,
         case when b.unidad = 'km' and b.km > 0 and b.costo > 0 then round(b.costo / b.km) end,
         b.tarifa_hora,
         case when b.tarifa_hora is not null and b.horas > 0 then round(b.horas * b.tarifa_hora) end,
         case when b.unidad = 'h' and v_dias > 0 and v_jornada > 0 then round(b.horas / (v_dias * v_jornada), 3) end,
         b.viajes, b.m3, round(b.ciclo, 0), b.revisar
    from base b
   where (b.con_datos or (b.activo and (p_obra is null or b.en_obra)))
   order by b.codigo;
end $$;

grant execute on function public.rendimiento_equipos(date, date, uuid) to authenticated;
