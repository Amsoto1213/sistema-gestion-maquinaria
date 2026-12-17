-- =============================================================================
-- Rendimiento: combustible de tanqueo a tanqueo (Amilcar, 17-dic-2026)
--
-- Antes: gal/h = galones del periodo / horas del periodo. El combustible que la
-- máquina ya traía no se contaba y, con periodos cortos, el número saltaba.
-- Ahora, cuando hay tramos (un tanqueo con lectura y otro anterior con lectura):
--   gal/h   = galones del tramo / (horómetro de este tanqueo - del anterior)
--   km/gal  = (odómetro de este tanqueo - del anterior) / galones del tramo
--   costo/h y costo/km igual, solo con tramos donde todo tanqueo tiene precio
-- El primer tanqueo de cada máquina es la base y sus galones no entran en el
-- consumo (sí en galones y costo del periodo). Sin tramos se usa el promedio de
-- antes; `tramos` = 0 le dice al panel que el número es estimado.
-- Supone que en cada tanqueo se llena el tanque.
-- La jornada de respaldo pasa a 8 (el parámetro ya está en 8).
-- Cambia lo que devuelve (columna `tramos`): se borra y se recrea.
-- =============================================================================

drop function public.rendimiento_equipos(date, date, uuid);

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
  a_revisar          integer,
  tramos             integer
)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare
  v_jornada numeric := coalesce((param('horas_jornada') #>> '{}')::numeric, 8);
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
  -- Tanqueo a tanqueo: cada tanqueo del periodo con lectura se mide contra el tanqueo
  -- anterior con lectura de la misma máquina (aunque sea de antes del periodo). Los
  -- galones del tramo son los de todos los tanqueos desde ese anterior hasta este
  -- (también los que no tuvieron lectura). El primer tanqueo de la máquina es la base.
  tramo as (
    select t.equipo_id, t.lectura - p.lectura as delta, g.galones, g.costo, g.sin_precio
      from tanqueos t
      cross join lateral (
        select x.lectura, x.capturado_en from tanqueos x
         where x.equipo_id = t.equipo_id and x.estado <> 'anulado' and x.lectura is not null
           and x.capturado_en < t.capturado_en
         order by x.capturado_en desc limit 1) p
      cross join lateral (
        select sum(x.galones) as galones,
               sum(coalesce(x.valor_cop, round(x.galones * x.precio_galon))) as costo,
               bool_or(x.valor_cop is null and x.precio_galon is null) as sin_precio
          from tanqueos x
         where x.equipo_id = t.equipo_id and x.estado <> 'anulado'
           and x.capturado_en > p.capturado_en and x.capturado_en <= t.capturado_en) g
     where t.fecha between p_desde and p_hasta and t.estado <> 'anulado' and t.lectura is not null
       and (p_obra is null or t.obra_id = p_obra)
       and t.lectura > p.lectura),
  tr as (
    select equipo_id, count(*)::int as n, sum(delta) as delta, sum(galones) as galones,
           sum(delta) filter (where not sin_precio) as delta_c, sum(costo) filter (where not sin_precio) as costo_c
      from tramo group by equipo_id),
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
           coalesce(tr.n, 0) as tramos, tr.delta as tr_delta, tr.galones as tr_galones,
           tr.delta_c as tr_delta_c, tr.costo_c as tr_costo_c,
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
      left join tr on tr.equipo_id = e.id
      left join vj on vj.equipo_id = e.id
      left join tarifas_equipo tf on tf.equipo_id = e.id)
  select b.id, b.codigo, b.tipo, b.tipo_nombre, b.clase, b.unidad, b.obra,
         b.horas, b.dias, b.standby, b.novedad, b.tanqueos, b.galones, b.sin_costo, b.costo, b.km,
         case when b.unidad = 'h' and b.tramos > 0 then round(b.tr_galones / b.tr_delta, 2)
              when b.unidad = 'h' and b.horas > 0 and b.galones > 0 then round(b.galones / b.horas, 2) end,
         case when b.unidad = 'km' and b.tramos > 0 then round(b.tr_delta / b.tr_galones, 2)
              when b.unidad = 'km' and b.km > 0 and b.galones > 0 then round(b.km / b.galones, 2) end,
         case when b.unidad = 'ninguna' and b.galones > 0 and v_dias > 0 then round(b.galones / v_dias, 2) end,
         case when b.unidad = 'h' and b.tr_delta_c > 0 then round(b.tr_costo_c / b.tr_delta_c)
              when b.unidad = 'h' and b.tramos = 0 and b.horas > 0 and b.costo > 0 then round(b.costo / b.horas) end,
         case when b.unidad = 'km' and b.tr_delta_c > 0 then round(b.tr_costo_c / b.tr_delta_c)
              when b.unidad = 'km' and b.tramos = 0 and b.km > 0 and b.costo > 0 then round(b.costo / b.km) end,
         b.tarifa_hora,
         case when b.tarifa_hora is not null and b.horas > 0 then round(b.horas * b.tarifa_hora) end,
         case when b.unidad = 'h' and v_dias > 0 and v_jornada > 0 then round(b.horas / (v_dias * v_jornada), 3) end,
         b.viajes, b.m3, round(b.ciclo, 0), b.revisar, b.tramos
    from base b
   where (b.con_datos or (b.activo and (p_obra is null or b.en_obra)))
   order by b.codigo;
end $$;

grant execute on function public.rendimiento_equipos(date, date, uuid) to authenticated;

-- R7 · Utilización: horas trabajadas / horas disponibles (lun–sáb × jornada).
create or replace function public.resumen_r7_utilizacion(p_desde date, p_hasta date, p_dia_inicio int)
returns table (equipo text, tipo text, obra text, horas numeric, horas_disponibles numeric, utilizacion numeric, dias_standby int)
language sql stable set search_path = public as $$
  with disp as (
    select count(*) * coalesce((param('horas_jornada') #>> '{}')::numeric, 8) as horas
      from generate_series(p_desde, p_hasta, interval '1 day') d
     where extract(isodow from d) < 7)
  select r.codigo, r.tipo_nombre, r.obra, r.horas, disp.horas, r.utilizacion, r.dias_standby
    from rendimiento_equipos(p_desde, p_hasta) r, disp
   where r.unidad = 'h'
   order by r.utilizacion nulls last, r.codigo
$$;
