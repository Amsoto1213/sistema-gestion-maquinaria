-- =============================================================================
-- HU-41 (S8): novedades que reporta la persona de campo, en cualquier momento
--
-- Hasta aquí una novedad solo nacía de un ítem en M del preoperacional. Ahora el
-- operador, el conductor o el mecánico reporta desde el celular un daño u otro
-- inconveniente. Reglas (Amilcar, 23-dic-2026):
--   * Reportar no bloquea ni cambia el estado de la máquina: decide la
--     administradora (bloquear_por_novedad o resolver_novedad).
--   * Bloquear la vuelve crítica: la máquina queda No apta y se libera como
--     cualquier No apto, con orden de trabajo y mecánico.
--   * Nada se borra: descartar es cerrar con motivo (cierre = 'descartada').
-- =============================================================================

alter type public.tipo_alerta add value if not exists 'novedad_campo';

alter table public.novedades
  alter column plantilla_item_id drop not null,
  alter column preoperacional_id drop not null,
  add column origen        text not null default 'preoperacional' check (origen in ('preoperacional', 'campo')),
  add column client_id     uuid unique,
  add column tipo          text check (tipo in ('dano', 'inconveniente')),
  add column reportada_por uuid references public.perfiles (id),
  add column obra_id       uuid references public.obras (id),
  add column recibida_en   timestamptz,
  add column bloqueada_por uuid references public.perfiles (id),
  add column bloqueada_en  timestamptz,
  add column cierre        text check (cierre in ('corregida', 'resuelta', 'descartada')),
  add column nota_cierre   text;

update public.novedades set cierre = 'corregida' where estado = 'cerrada';

-- El CHECK anterior exigía orden de trabajo para cerrar; resolver o descartar lleva nota.
do $$
declare v text;
begin
  select conname into strict v from pg_constraint
   where conrelid = 'public.novedades'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%orden_trabajo%';
  execute format('alter table public.novedades drop constraint %I', v);
end $$;

alter table public.novedades
  add constraint novedades_origen_ck check (
    (origen = 'preoperacional' and plantilla_item_id is not null and preoperacional_id is not null)
    or (origen = 'campo' and client_id is not null and tipo is not null and reportada_por is not null and descripcion is not null)),
  add constraint novedades_cierre_ck check (
    (estado = 'abierta' and cierre is null)
    or (estado = 'cerrada' and cerrada_en is not null and cierre is not null
        and case when cierre = 'corregida' then orden_trabajo is not null
                 else origen = 'campo' and nota_cierre is not null end));

create index novedades_reportada_por_idx on public.novedades (reportada_por, abierta_en desc) where origen = 'campo';
create index novedades_abierta_en_idx on public.novedades (abierta_en desc);

comment on column public.novedades.origen is 'preoperacional: ítem en M. campo: la reportó la persona desde el celular (HU-41)';
comment on column public.novedades.critico is 'Bloquea la máquina. En las de campo nace en false y solo la administradora la pone en true';

-- Una de campo sin bloquear no cambia el estado de la máquina.
create or replace function public.estado_calculado(p_equipo uuid, p_manual public.estado_equipo)
returns public.estado_equipo language sql stable security definer set search_path = public as $$
  with por_novedad as (
    select case
      when exists (select 1 from novedades where equipo_id = p_equipo and estado = 'abierta' and critico)
        then 'no_apto'::estado_equipo
      when exists (select 1 from novedades where equipo_id = p_equipo and estado = 'abierta' and origen = 'preoperacional')
        then 'restringido'::estado_equipo
      else 'operativo'::estado_equipo end as e
  )
  select case when prioridad_estado(p_manual) >= prioridad_estado(e) then p_manual else e end
  from por_novedad
$$;

-- El celular la manda por la cola. Idempotente por client_id. Nunca rechaza por
-- regla de negocio: lo que falte se completa.
-- p = { client_id, equipo_id, obra_id, tipo, descripcion, capturado_en }
create function public.reportar_novedad(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_perfil  perfiles;
  v_asig    asignaciones;
  v_client  uuid := (p ->> 'client_id')::uuid;
  v_cuando  timestamptz := least(coalesce((p ->> 'capturado_en')::timestamptz, now()), now());
  v_tipo    text := case when p ->> 'tipo' = 'dano' then 'dano' else 'inconveniente' end;
  v_texto   text := coalesce(nullif(left(trim(p ->> 'descripcion'), 1000), ''), 'Sin descripción');
  v_equipo  uuid;
  v_id      uuid;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario inactivo o sin perfil' using errcode = '42501'; end if;
  if v_client is null then raise exception 'Falta client_id' using errcode = 'P0001'; end if;

  -- Persona, máquina y obra salen de la asignación a la hora de captura; lo que
  -- mandó el celular es el respaldo.
  select * into v_asig from asignaciones where perfil_id = v_perfil.id and vigencia @> v_cuando limit 1;
  v_equipo := coalesce(v_asig.equipo_id, (p ->> 'equipo_id')::uuid);
  if v_equipo is null then raise exception 'La novedad no dice de qué máquina es' using errcode = 'P0001'; end if;

  insert into novedades (origen, client_id, equipo_id, obra_id, tipo, descripcion, reportada_por, critico, abierta_en, recibida_en)
  values ('campo', v_client, v_equipo,
          case when v_asig.id is not null then v_asig.obra_id else (p ->> 'obra_id')::uuid end,
          v_tipo, v_texto, v_perfil.id, false, v_cuando, now())
  on conflict (client_id) do nothing
  returning id into v_id;

  if v_id is null then
    select id into v_id from novedades where client_id = v_client and reportada_por = v_perfil.id;
    if v_id is null then raise exception 'Esa novedad es de otra persona' using errcode = '42501'; end if;
    return jsonb_build_object('id', v_id, 'duplicado', true);
  end if;

  insert into alertas (tipo, equipo_id, novedad_id, mensaje)
  select 'novedad_campo', e.id, v_id,
         e.codigo || ': ' || v_perfil.nombre || case v_tipo when 'dano' then ' reportó un daño: ' else ' reportó un inconveniente: ' end
         || case when length(v_texto) > 140 then left(v_texto, 140) || '…' else v_texto end
    from equipos e where e.id = v_equipo;
  return jsonb_build_object('id', v_id, 'duplicado', false);
end $$;
grant execute on function public.reportar_novedad(jsonb) to authenticated;

-- Lo que ve la persona: si su máquina está bloqueada por una novedad de campo (la
-- haya reportado quien la haya reportado) y qué pasó con las suyas.
create function public.mis_novedades(p_dias int default 60)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from perfiles where id = auth.uid() and activo) then
    raise exception 'Usuario inactivo o sin perfil' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'bloqueo', (
      select jsonb_build_object('equipo_id', e.id, 'equipo', e.codigo, 'motivo', n.descripcion, 'desde', n.bloqueada_en)
        from asignaciones a
        join novedades n on n.equipo_id = a.equipo_id and n.estado = 'abierta' and n.origen = 'campo' and n.critico
        join equipos e on e.id = n.equipo_id
       where a.perfil_id = auth.uid() and a.vigencia @> now()
       order by n.bloqueada_en limit 1),
    'novedades', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.abierta_en desc), '[]')
        from (select n.client_id, e.codigo as equipo, n.tipo, n.descripcion, n.abierta_en,
                     case when n.estado = 'cerrada' then n.cierre when n.critico then 'bloqueada' else 'reportada' end as resultado,
                     n.nota_cierre, n.cerrada_en
                from novedades n join equipos e on e.id = n.equipo_id
               where n.reportada_por = auth.uid() and n.origen = 'campo' and n.abierta_en >= now() - make_interval(days => p_dias)
               order by n.abierta_en desc limit 100) x));
end $$;
grant execute on function public.mis_novedades(int) to authenticated;

-- La administradora ya decidió: su alerta deja de estar sin ver.
create function public.ver_alertas_novedad(p_id uuid)
returns void language sql security definer set search_path = public as $$
  update alertas set vista_en = now(), vista_por = auth.uid() where novedad_id = p_id and vista_en is null
$$;

-- Bloquear la máquina: la novedad pasa a crítica y el equipo a No apto.
create function public.bloquear_por_novedad(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_equipo uuid;
begin
  if not es_admin() then raise exception 'Solo la administradora bloquea equipos' using errcode = '42501'; end if;
  update novedades set critico = true, bloqueada_por = auth.uid(), bloqueada_en = now()
   where id = p_id and estado = 'abierta' and origen = 'campo' and not critico
  returning equipo_id into v_equipo;
  if v_equipo is null then raise exception 'Esa novedad ya estaba cerrada o bloqueada' using errcode = 'P0001'; end if;
  perform recalcular_estado_equipo(v_equipo);
  perform ver_alertas_novedad(p_id);
end $$;
grant execute on function public.bloquear_por_novedad(uuid) to authenticated;

-- Cerrar una que no bloqueó: 'resuelta' (qué se hizo) o 'descartada' (por qué).
-- Una bloqueada se libera con cerrar_novedad o liberar_equipo.
create function public.resolver_novedad(p_id uuid, p_cierre text, p_nota text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_nota text := nullif(trim(p_nota), '');
  v_nov  novedades;
begin
  if not es_admin() then raise exception 'Solo la administradora cierra novedades' using errcode = '42501'; end if;
  if p_cierre is null or p_cierre not in ('resuelta', 'descartada') then raise exception 'Cierre desconocido' using errcode = 'P0001'; end if;
  if v_nota is null then raise exception 'Escriba qué se hizo o por qué se descarta' using errcode = 'P0001'; end if;
  select * into v_nov from novedades where id = p_id for update;
  if v_nov.id is null or v_nov.estado = 'cerrada' then raise exception 'Novedad inexistente o ya cerrada' using errcode = 'P0001'; end if;
  if v_nov.origen <> 'campo' then raise exception 'Una novedad del preoperacional se cierra con orden de trabajo' using errcode = 'P0001'; end if;
  if v_nov.critico then raise exception 'La máquina está bloqueada: libérela con orden de trabajo' using errcode = 'P0001'; end if;
  update novedades set estado = 'cerrada', cierre = p_cierre, nota_cierre = left(v_nota, 1000), cerrada_por = auth.uid(), cerrada_en = now()
   where id = p_id;
  perform ver_alertas_novedad(p_id);
end $$;
grant execute on function public.resolver_novedad(uuid, text, text) to authenticated;

-- Cerrar con orden de trabajo y liberar: igual que antes, más el resultado.
create or replace function public.cerrar_novedad(p_id uuid, p_orden_trabajo text, p_mecanico_nombre text,
                                                 p_corregida_en timestamptz default now(), p_mecanico_id uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_equipo uuid;
begin
  if not es_admin() then raise exception 'Solo la administradora cierra novedades' using errcode = '42501'; end if;
  if nullif(trim(p_orden_trabajo), '') is null then raise exception 'Falta la orden de trabajo'; end if;
  update novedades
     set estado = 'cerrada', cierre = 'corregida', orden_trabajo = p_orden_trabajo, mecanico_nombre = p_mecanico_nombre,
         mecanico_id = p_mecanico_id, corregida_en = p_corregida_en,
         cerrada_por = auth.uid(), cerrada_en = now()
   where id = p_id and estado = 'abierta'
  returning equipo_id into v_equipo;
  if v_equipo is null then raise exception 'Novedad inexistente o ya cerrada'; end if;
  perform recalcular_estado_equipo(v_equipo);
  perform marcar_preop_liberados(v_equipo);
end $$;

create or replace function public.liberar_equipo(p_equipo uuid, p_orden_trabajo text, p_mecanico_nombre text,
                                      p_corregida_en timestamptz default now())
returns int language plpgsql security definer set search_path = public as $$
declare
  v_n int;
begin
  if not es_admin() then raise exception 'Solo la administradora libera equipos' using errcode = '42501'; end if;
  if nullif(trim(p_orden_trabajo), '') is null then raise exception 'Falta la orden de trabajo'; end if;
  if nullif(trim(p_mecanico_nombre), '') is null then raise exception 'Falta el mecánico'; end if;
  update novedades
     set estado = 'cerrada', cierre = 'corregida', orden_trabajo = trim(p_orden_trabajo), mecanico_nombre = trim(p_mecanico_nombre),
         corregida_en = coalesce(p_corregida_en, now()), cerrada_por = auth.uid(), cerrada_en = now()
   where equipo_id = p_equipo and estado = 'abierta' and critico;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'Ese equipo no tiene fallas críticas abiertas' using errcode = 'P0001'; end if;
  perform recalcular_estado_equipo(p_equipo);
  perform marcar_preop_liberados(p_equipo);
  return v_n;
end $$;

-- El tablero, los resúmenes y los avisos de envío también cuentan las de campo.
CREATE OR REPLACE FUNCTION public.tablero_hoy(p_obra uuid DEFAULT NULL::uuid)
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
         and e.estado <> 'fuera_servicio'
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

create or replace function public.resumen_r2_novedades_abiertas(p_desde date, p_hasta date, p_dia_inicio int)
returns table (equipo text, obra text, item text, tipo text, dias_abierta int, vence_en timestamptz, vence_pronto boolean)
language sql stable set search_path = public as $$
  select e.codigo, o.nombre, coalesce(pi.texto, n.descripcion),
         case when n.critico then 'Crítica (NO APTO)' when n.origen = 'campo' then 'Reportada en campo' else 'No crítica (RESTR.)' end,
         (fecha_local(now()) - fecha_local(n.abierta_en))::int,
         n.vence_en,
         n.vence_en is not null and n.vence_en < now() + interval '24 hours'
    from novedades n
    join equipos e on e.id = n.equipo_id
    left join plantilla_items pi on pi.id = n.plantilla_item_id
    left join ubicaciones_equipo u on u.equipo_id = n.equipo_id and u.vigencia @> now()
    left join obras o on o.id = u.obra_id
   where n.estado = 'abierta'
   order by (n.vence_en is not null and n.vence_en < now() + interval '24 hours') desc, n.critico desc, n.abierta_en
$$;

create or replace function public.resumen_r5_semana_obra(p_desde date, p_hasta date, p_dia_inicio int)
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
         (select count(*)::int from novedades n left join preoperacionales p on p.id = n.preoperacional_id
           where coalesce(p.obra_id, n.obra_id) = o.id and fecha_local(n.abierta_en) between p_desde and p_hasta),
         (select count(*)::int from novedades n left join preoperacionales p on p.id = n.preoperacional_id
           where coalesce(p.obra_id, n.obra_id) = o.id and n.estado = 'cerrada' and fecha_local(n.cerrada_en) between p_desde and p_hasta)
    from obras o
   where o.activa
   order by o.nombre
$$;

create or replace view public.envios_sin_resolver with (security_invoker = true) as
select ef.client_id, ef.tipo, ef.error, ef.intentos, ef.detenido, ef.datos,
       ef.capturado_en, ef.primer_aviso_en, ef.ultimo_aviso_en,
       ef.perfil_id, p.nombre as operador_nombre, p.usuario as operador_usuario,
       ef.equipo_id, e.codigo as equipo_codigo,
       ef.obra_id, o.nombre as obra_nombre
  from public.envios_fallidos ef
  join public.perfiles p on p.id = ef.perfil_id
  left join public.equipos e on e.id = ef.equipo_id
  left join public.obras o on o.id = ef.obra_id
 where not exists (select 1 from public.reportes_diarios r where r.client_id = ef.client_id)
   and not exists (select 1 from public.preoperacionales r where r.client_id = ef.client_id)
   and not exists (select 1 from public.tanqueos r where r.client_id = ef.client_id)
   and not exists (select 1 from public.viajes_material r where r.client_id = ef.client_id)
   and not exists (select 1 from public.solicitudes_combustible r where r.client_id = ef.client_id)
   and not exists (select 1 from public.firmas_obra r where r.client_id = ef.client_id)
   and not exists (select 1 from public.novedades r where r.client_id = ef.client_id);
