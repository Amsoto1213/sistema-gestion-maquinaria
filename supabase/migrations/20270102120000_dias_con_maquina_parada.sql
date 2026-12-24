-- =============================================================================
-- S8 (decisión de Amilcar, 24-dic-2026): un día entero con la máquina parada no
-- cuenta como control diario faltante. Parada es No apta, varada, en
-- mantenimiento o fuera de servicio. El día en que se dañó o volvió a operar sí
-- se pide: pudo haber trabajado.
--
-- Se mira el estado que tenía cada día, no el de hoy: antes, al volver a operar
-- salían de nuevo los días que estuvo parada.
-- =============================================================================

create function public.equipo_parado(p_equipo uuid, p_rango tstzrange)
returns boolean language sql stable security definer set search_path = public as $$
  with cambios as (
    -- El estado que pone la administradora queda en auditoría en cada cambio.
    select id, hecho_en, antes ->> 'estado_manual' as antes, despues ->> 'estado_manual' as despues
      from auditoria
     where tabla = 'equipos' and registro_id = p_equipo and operacion = 'UPDATE' and despues ? 'estado_manual'
  ), tramos as (
    select despues as estado, tstzrange(hecho_en, lead(hecho_en) over (order by hecho_en, id), '[)') as rango from cambios
    union all
    -- Antes del primer cambio, o siempre si nunca cambió.
    select coalesce((select antes from cambios order by hecho_en, id limit 1), e.estado_manual::text),
           tstzrange(null, (select min(hecho_en) from cambios), '[)')
      from equipos e where e.id = p_equipo
  ), parada as (
    select rango from tramos where estado in ('varado', 'mantenimiento', 'fuera_servicio')
    union all
    -- No apta: mientras tuvo una falla crítica abierta o la administradora la bloqueó.
    select tstzrange(coalesce(bloqueada_en, abierta_en), case when cerrada_en is not null then greatest(cerrada_en, bloqueada_en, abierta_en) end, '[)')
      from novedades where equipo_id = p_equipo and critico
  )
  select coalesce(range_agg(rango) @> p_rango, false) from parada
$$;

-- Igual que en 20261226140000, sin los días en que la máquina estuvo parada.
create or replace function public.controles_faltantes(p_desde date, p_hasta date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then raise exception 'Solo la administradora' using errcode = '42501'; end if;
  if not coalesce((param('controles_admin') #>> '{}')::boolean, false) then return null; end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(f) order by f.fecha desc, f.equipo), '[]') from (
      select distinct on (d.dia, e.id) d.dia as fecha, e.id as equipo_id, e.codigo as equipo, pf.nombre as operador
        from dias_laborables(p_desde, least(p_hasta, fecha_local(now()) - 1)) d
        join asignaciones a on a.equipo_id is not null and a.vigencia && d.rango
        join perfiles pf on pf.id = a.perfil_id and pf.rol = 'operador'
        join equipos e on e.id = a.equipo_id and e.activo
       where not equipo_parado(e.id, d.rango)
         and not exists (select 1 from reportes_diarios r
                          where r.fecha = d.dia and r.estado <> 'anulado'
                            and (r.equipo_id = e.id or r.operador_id = a.perfil_id))
       order by d.dia, e.id, a.desde desc) f);
end $$;

-- Igual que en 20261228120000: el control de hoy no se pide si lleva parada todo el día.
create or replace function public.tablero_hoy(p_obra uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hoy date := fecha_local(now());
begin
  if not es_admin() then raise exception 'Solo la administradora ve el tablero' using errcode = '42501'; end if;

  return jsonb_build_object(
    'fecha', v_hoy,

    -- Equipos activos con su obra y su operador, del peor estado al mejor.
    'equipos', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', e.id, 'codigo', e.codigo, 'tipo', te.nombre, 'estado', e.estado,
               'obra', o.nombre, 'operador', pf.nombre)
             order by case e.estado when 'no_apto' then 1 when 'restringido' then 2 when 'varado' then 3
                                    when 'mantenimiento' then 4 when 'fuera_servicio' then 5 else 6 end, e.codigo), '[]')
        from equipos e
        join tipos_equipo te on te.codigo = e.tipo
        left join ubicaciones_equipo u on u.equipo_id = e.id and u.vigencia @> now()
        left join obras o on o.id = u.obra_id
        left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
        left join perfiles pf on pf.id = a.perfil_id
       where e.activo and (p_obra is null or u.obra_id = p_obra)),

    -- Operadores, conductores y mecánicos con máquina que no han enviado el preoperacional de hoy.
    'sin_preoperacional', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'persona', pf.nombre, 'telefono', pf.telefono, 'equipo', e.codigo, 'obra', o.nombre)
             order by o.nombre, pf.nombre), '[]')
        from asignaciones a
        join perfiles pf on pf.id = a.perfil_id and pf.activo
        join equipos e on e.id = a.equipo_id and e.activo
        left join obras o on o.id = a.obra_id
       where a.vigencia @> now() and pf.rol in ('operador', 'volquetero', 'mecanico')
         and e.estado <> 'fuera_servicio'
         and (p_obra is null or a.obra_id = p_obra)
         and not exists (select 1 from preoperacionales p
                          where p.fecha = v_hoy and p.estado <> 'anulado'
                            and (p.operador_id = a.perfil_id or p.equipo_id = a.equipo_id))),

    -- Operadores con máquina sin el control diario de hoy (lo mandan al terminar la jornada).
    'sin_control_diario', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'persona', pf.nombre, 'telefono', pf.telefono, 'equipo', e.codigo, 'obra', o.nombre)
             order by o.nombre, pf.nombre), '[]')
        from asignaciones a
        join perfiles pf on pf.id = a.perfil_id and pf.activo
        join equipos e on e.id = a.equipo_id and e.activo
        left join obras o on o.id = a.obra_id
       where a.vigencia @> now() and pf.rol = 'operador'
         -- Parada todo el día: no hay horas que reportar.
         and not equipo_parado(e.id, tstzrange(v_hoy::timestamp at time zone 'America/Bogota', now(), '[]'))
         and (p_obra is null or a.obra_id = p_obra)
         and not exists (select 1 from reportes_diarios r
                          where r.fecha = v_hoy and r.estado <> 'anulado'
                            and (r.operador_id = a.perfil_id or r.equipo_id = a.equipo_id))),

    -- Novedades abiertas: vencidas y críticas primero, luego las más viejas.
    'novedades', (
      select jsonb_build_object(
               'abiertas', count(*),
               'vencidas', count(*) filter (where n.vence_en < now()),
               'criticas', count(*) filter (where n.critico),
               'lista', coalesce(jsonb_agg(jsonb_build_object(
                          'id', n.id, 'equipo', e.codigo, 'item', coalesce(pi.texto, n.descripcion), 'origen', n.origen, 'critico', n.critico,
                          'abierta_en', n.abierta_en, 'vence_en', n.vence_en,
                          'vencida', n.vence_en < now(), 'veces', n.veces_reportada)
                        order by (n.vence_en < now()) desc nulls last, n.critico desc, n.abierta_en)
                        , '[]'))
        from novedades n
        join equipos e on e.id = n.equipo_id
        left join plantilla_items pi on pi.id = n.plantilla_item_id
        left join ubicaciones_equipo u on u.equipo_id = n.equipo_id and u.vigencia @> now()
       where n.estado = 'abierta' and (p_obra is null or u.obra_id = p_obra)),

    -- Preoperacionales sin Vo.Bo.: los RESTR. primero, luego los más viejos.
    'vobo_pendientes', (
      select jsonb_build_object(
               'total', count(*),
               'restringidos', count(*) filter (where p.concepto = 'RESTR'),
               'lista', coalesce((jsonb_agg(jsonb_build_object(
                          'id', p.id, 'fecha', p.fecha, 'equipo', e.codigo, 'operador', pf.nombre,
                          'concepto', p.concepto)
                        order by (p.concepto = 'RESTR') desc, p.fecha, e.codigo)), '[]'))
        from preoperacionales p
        join equipos e on e.id = p.equipo_id
        join perfiles pf on pf.id = p.operador_id
       where p.vobo_en is null and p.estado <> 'anulado'
         and (p_obra is null or p.obra_id = p_obra)),

    -- Controles diarios sin la firma del representante de la obra (HU-37).
    'firma_pendientes', (
      select jsonb_build_object('total', count(*), 'mas_viejo', min(r.fecha))
        from reportes_diarios r
       where r.representante_firmado_en is null and r.estado <> 'anulado'
         and (p_obra is null or r.obra_id = p_obra)),

    -- Pedidos de combustible pendientes, el más viejo arriba.
    'solicitudes', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', s.id, 'equipo', e.codigo, 'obra', o.nombre, 'solicitante', pf.nombre,
               'nota', s.nota, 'capturado_en', s.capturado_en)
             order by s.capturado_en), '[]')
        from solicitudes_combustible s
        join equipos e on e.id = s.equipo_id
        join perfiles pf on pf.id = s.solicitante_id
        left join obras o on o.id = s.obra_id
       where s.estado = 'pendiente' and (p_obra is null or s.obra_id = p_obra))
  );
end $function$;
