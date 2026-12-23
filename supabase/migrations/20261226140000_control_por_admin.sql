-- Controles diarios que hace la administradora (pedido de Amilcar, 22-dic-2026).
-- TEMPORAL, mientras los operadores se adaptan: si a un operador se le pasó un
-- día, la administradora lo hace en el panel. Queda dicho quién lo hizo y sin
-- firmas: nadie firma por otro.
-- Para apagarlo, sin tocar los controles ya hechos:
--   update parametros set valor = 'false' where clave = 'controles_admin';
insert into public.parametros (clave, valor) values ('controles_admin', 'true'::jsonb);

alter table public.reportes_diarios add column hecho_por uuid references public.perfiles (id);
comment on column public.reportes_diarios.hecho_por is
  'Administradora que lo hizo en el panel porque faltaba; vacío = lo hizo el operador en su celular';

-- Solo la administradora hace controles a nombre de otro: del celular nunca llega.
create function public.limpiar_hecho_por()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not es_admin() then new.hecho_por := null; end if;
  return new;
end $$;
create trigger t01_hecho_por before insert on public.reportes_diarios
  for each row execute function public.limpiar_hecho_por();

-- Lo del celular sigue igual. Lo de la administradora trae su contexto de crear_control_admin.
drop trigger t10_contexto on public.reportes_diarios;
create trigger t10_contexto before insert on public.reportes_diarios
  for each row when (new.hecho_por is null)
  execute function public.fijar_contexto_reporte('operador_id', 'equipo', 'revision');
drop trigger t20_reglas on public.reportes_diarios;
create trigger t20_reglas before insert on public.reportes_diarios
  for each row when (new.hecho_por is null)
  execute function public.reglas_reporte_diario();

-- Las horas de un control salen de la lectura del anterior. Si entra, cambia o se
-- anula uno, el siguiente de esa máquina se vuelve a calcular: así un día
-- agregado no se cobra dos veces.
create function public.recalcular_control_siguiente()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_equipo uuid;
  v_fecha  date;
  v_antes  numeric;
  v_cuenta integer;
  v_motivo text := coalesce(current_setting('app.motivo', true), '');
begin
  if tg_op = 'UPDATE' and new.lectura_final = old.lectura_final and new.equipo_id = old.equipo_id
     and (new.estado = 'anulado') = (old.estado = 'anulado') then
    return null;
  end if;
  foreach v_equipo in array case when tg_op = 'UPDATE' and new.equipo_id <> old.equipo_id
                                 then array[old.equipo_id, new.equipo_id] else array[new.equipo_id] end loop
    select min(fecha) into v_fecha from reportes_diarios
     where equipo_id = v_equipo and fecha > new.fecha and estado <> 'anulado';
    continue when v_fecha is null;
    v_antes := lectura_anterior(v_equipo, v_fecha);

    select c.numero into v_cuenta from reportes_diarios r join cuentas_cobro c on c.id = r.cuenta_id
     where r.equipo_id = v_equipo and r.fecha = v_fecha and r.estado <> 'anulado'
       and r.lectura_inicial is distinct from v_antes limit 1;
    if found then
      -- Un reporte del celular nunca se rechaza: se deja la cuenta como está.
      continue when not es_admin();
      raise exception 'El control siguiente, del %, ya va en la cuenta de cobro N.º %. Anule la cuenta para cambiar este día.',
        to_char(v_fecha, 'DD/MM/YYYY'), v_cuenta using errcode = 'P0001';
    end if;

    if v_motivo = '' then
      perform set_config('app.motivo', 'Entró el control del ' || to_char(new.fecha, 'DD/MM/YYYY'), true);
    end if;
    update reportes_diarios set lectura_inicial = v_antes
     where equipo_id = v_equipo and fecha = v_fecha and estado <> 'anulado'
       and lectura_inicial is distinct from v_antes;
    -- Si quedó a revisar por el exceso de horas y ya no lo tiene, ese motivo sobra.
    update reportes_diarios r
       set motivo_revision = m.resto,
           estado = case when m.resto is null then 'enviado' else r.estado end
      from (select id, nullif(array_to_string(array(
                     select x from unnest(string_to_array(motivo_revision, '; ')) x
                      where x not like 'más de % h en un día'), '; '), '') as resto
              from reportes_diarios) m
     where m.id = r.id and r.equipo_id = v_equipo and r.fecha = v_fecha and r.estado = 'a_revisar'
       and r.motivo_revision like '%más de % h en un día%'
       and r.trabajado <= coalesce((param('max_horas_dia') #>> '{}')::numeric, 24);
    perform set_config('app.motivo', v_motivo, true);
  end loop;
  return null;
end $$;
create trigger t31_siguiente after insert or update of lectura_final, estado, equipo_id on public.reportes_diarios
  for each row execute function public.recalcular_control_siguiente();

-- Quién tenía la máquina ese día, en qué obra y entre qué lecturas cabe el control.
create function public.contexto_control(p_equipo uuid, p_fecha date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_dia tstzrange := tstzrange(p_fecha::timestamp at time zone 'America/Bogota',
                               (p_fecha + 1)::timestamp at time zone 'America/Bogota', '[)');
begin
  if not es_admin() then raise exception 'Solo la administradora' using errcode = '42501'; end if;
  return jsonb_build_object(
    'operador_id', (select a.perfil_id from asignaciones a join perfiles p on p.id = a.perfil_id and p.rol = 'operador'
                     where a.equipo_id = p_equipo and a.vigencia && v_dia order by a.desde desc limit 1),
    'obra_id', (select u.obra_id from ubicaciones_equipo u
                 where u.equipo_id = p_equipo and u.vigencia && v_dia order by lower(u.vigencia) desc limit 1),
    'unidad', (select unidad from equipos where id = p_equipo),
    'anterior', lectura_anterior(p_equipo, p_fecha),
    'siguiente', (select jsonb_build_object('fecha', r.fecha, 'lectura_final', r.lectura_final)
                    from reportes_diarios r
                   where r.equipo_id = p_equipo and r.fecha > p_fecha and r.estado <> 'anulado'
                   order by r.fecha, r.lectura_final limit 1));
end $$;
grant execute on function public.contexto_control(uuid, date) to authenticated;

-- Días de lunes a sábado en que un operador tenía máquina y no hay control. Null = apagado.
create function public.controles_faltantes(p_desde date, p_hasta date)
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
        join equipos e on e.id = a.equipo_id and e.activo and e.estado <> 'fuera_servicio'
       where not exists (select 1 from reportes_diarios r
                          where r.fecha = d.dia and r.estado <> 'anulado'
                            and (r.equipo_id = e.id or r.operador_id = a.perfil_id))
       order by d.dia, e.id, a.desde desc) f);
end $$;
grant execute on function public.controles_faltantes(date, date) to authenticated;

-- p: {client_id, equipo_id, operador_id, obra_id, fecha, lectura_final, hubo_standby,
--     actividad_id, recibo, observaciones}. Repetir el client_id no duplica.
create function public.crear_control_admin(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id       uuid;
  v_equipo   uuid := (p ->> 'equipo_id')::uuid;
  v_operador uuid := (p ->> 'operador_id')::uuid;
  v_fecha    date := (p ->> 'fecha')::date;
  v_final    numeric := round((p ->> 'lectura_final')::numeric, 1);
  v_ctx      jsonb;
  v_antes    numeric;
  v_max      numeric := coalesce((param('max_horas_dia') #>> '{}')::numeric, 24);
begin
  if not es_admin() then raise exception 'Solo la administradora hace controles que faltan' using errcode = '42501'; end if;
  select id into v_id from reportes_diarios where client_id = (p ->> 'client_id')::uuid;
  if found then return v_id; end if;
  if not coalesce((param('controles_admin') #>> '{}')::boolean, false) then
    raise exception 'La opción de hacer controles desde el panel está apagada' using errcode = 'P0001';
  end if;
  if v_equipo is null or v_operador is null or v_fecha is null or v_final is null then
    raise exception 'Faltan la máquina, el operador, la fecha o la lectura final' using errcode = 'P0001';
  end if;
  if v_fecha > fecha_local(now()) then raise exception 'Ese día no ha llegado' using errcode = 'P0001'; end if;
  if not exists (select 1 from perfiles where id = v_operador and rol = 'operador') then
    raise exception 'Escoja un operador' using errcode = 'P0001';
  end if;
  if exists (select 1 from reportes_diarios where fecha = v_fecha and estado <> 'anulado' and equipo_id = v_equipo) then
    raise exception 'Esa máquina ya tiene control de ese día' using errcode = 'P0001';
  end if;
  if exists (select 1 from reportes_diarios where fecha = v_fecha and estado <> 'anulado' and operador_id = v_operador) then
    raise exception 'Ese operador ya tiene control de ese día' using errcode = 'P0001';
  end if;

  v_ctx := contexto_control(v_equipo, v_fecha);
  v_antes := (v_ctx ->> 'anterior')::numeric;
  if v_final < v_antes then
    raise exception 'La lectura es menor que la anterior (%)', replace(trim_scale(v_antes)::text, '.', ',') using errcode = 'P0001';
  end if;
  if v_final > (v_ctx #>> '{siguiente,lectura_final}')::numeric then
    raise exception 'La lectura es mayor que la del control siguiente (%)',
      replace(trim_scale((v_ctx #>> '{siguiente,lectura_final}')::numeric)::text, '.', ',') using errcode = 'P0001';
  end if;
  if v_ctx ->> 'unidad' = 'h' and v_final - v_antes > v_max then
    raise exception 'Son más de % h desde la lectura anterior. Haga primero los días de antes.', v_max using errcode = 'P0001';
  end if;

  insert into reportes_diarios (client_id, operador_id, equipo_id, obra_id, fecha, preoperacional_id, lectura_inicial,
                                lectura_final, hubo_standby, actividad_id, recibo, observaciones, capturado_en, hecho_por)
  values ((p ->> 'client_id')::uuid, v_operador, v_equipo, nullif(p ->> 'obra_id', '')::uuid, v_fecha,
          (select id from preoperacionales where equipo_id = v_equipo and fecha = v_fecha and estado <> 'anulado'
            order by (estado = 'enviado') desc, capturado_en limit 1),
          v_antes, v_final, coalesce((p ->> 'hubo_standby')::boolean, false), (p ->> 'actividad_id')::smallint,
          nullif(trim(p ->> 'recibo'), ''), nullif(trim(p ->> 'observaciones'), ''), now(), auth.uid())
  returning id into v_id;
  return v_id;
end $$;
grant execute on function public.crear_control_admin(jsonb) to authenticated;
