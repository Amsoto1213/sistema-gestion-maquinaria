-- =============================================================================
-- S8 (decisión de Amilcar, 24-dic-2026): la administradora también crea, desde
-- el panel, los viajes de material y los tanqueos que no se reportaron.
--
-- Igual que el control diario hecho por ella (20261226140000): quedan a nombre
-- de quien hizo el trabajo, `hecho_por` dice quién los escribió, van sin firmas y
-- se apagan con el mismo parámetro `controles_admin`.
--
-- `capturado_en` es la hora en que pasó. Si el papel no la trae, son las 12:00
-- a. m. de ese día y el panel la muestra en blanco: no se inventa una hora.
-- Cuándo lo escribió ella es `recibido_en`.
-- =============================================================================

alter table public.viajes_material add column hecho_por uuid references public.perfiles (id);
alter table public.tanqueos        add column hecho_por uuid references public.perfiles (id);
comment on column public.viajes_material.hecho_por is 'La administradora que creó el viaje en el panel. Null = llegó del celular.';
comment on column public.tanqueos.hecho_por is 'La administradora que creó el tanqueo en el panel. Null = llegó del celular.';

-- Lo que manda un celular nunca dice que se hizo en el panel.
create function public.limpiar_hecho_por_panel()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not es_admin() then new.hecho_por := null; end if;
  return new;
end $$;
create trigger t01_hecho_por before insert on public.viajes_material
  for each row execute function public.limpiar_hecho_por_panel();
create trigger t01_hecho_por before insert on public.tanqueos
  for each row execute function public.limpiar_hecho_por_panel();

-- La persona, la máquina, la obra y la fecha son las que ella escogió.
drop trigger t10_contexto on public.viajes_material;
create trigger t10_contexto before insert on public.viajes_material
  for each row when (new.hecho_por is null)
  execute function public.fijar_contexto_reporte('conductor_id', 'equipo', 'revision');
drop trigger t10_contexto on public.tanqueos;
create trigger t10_contexto before insert on public.tanqueos
  for each row when (new.equipo_id is not null and new.hecho_por is null)
  execute function public.fijar_contexto_reporte('despachado_por', 'obra', 'revision');
drop trigger t10_contexto_bodega on public.tanqueos;
create trigger t10_contexto_bodega before insert on public.tanqueos
  for each row when (new.equipo_id is null and new.hecho_por is null)
  execute function public.fijar_contexto_reporte('despachado_por', 'obra', 'revision', 'obra_libre');
drop trigger t15_obra_del_equipo on public.tanqueos;
create trigger t15_obra_del_equipo before insert on public.tanqueos
  for each row when (new.hecho_por is null) execute function public.obra_del_tanqueo();
drop trigger t20_reglas on public.tanqueos;
create trigger t20_reglas before insert on public.tanqueos
  for each row when (new.hecho_por is null) execute function public.reglas_tanqueo();

-- Un tanqueo sin hora atiende los pedidos de todo ese día.
create or replace function public.cerrar_solicitudes_por_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_medianoche timestamptz := new.fecha::timestamp at time zone 'America/Bogota';
  v_hasta      timestamptz := new.capturado_en;
begin
  if new.hecho_por is not null and new.capturado_en = v_medianoche then
    v_hasta := least(v_medianoche + interval '1 day', now());
  end if;
  update solicitudes_combustible
     set estado = 'atendida', atendida_por_tanqueo_id = new.id, atendida_en = v_hasta
   where equipo_id = new.equipo_id and estado = 'pendiente' and capturado_en <= v_hasta;
  return null;
end $$;

-- Lo que se propone al crear un viaje o un tanqueo: quién tenía la máquina ese
-- día, su obra, las lecturas vecinas y cuántos hay ya, para no repetir.
create function public.contexto_oficina(p_equipo uuid, p_fecha date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_dia  tstzrange := tstzrange(p_fecha::timestamp at time zone 'America/Bogota',
                                (p_fecha + 1)::timestamp at time zone 'America/Bogota', '[)');
  v_obra uuid;
begin
  if not es_admin() then raise exception 'Solo la administradora' using errcode = '42501'; end if;
  select u.obra_id into v_obra from ubicaciones_equipo u
   where u.equipo_id = p_equipo and u.vigencia && v_dia order by lower(u.vigencia) desc limit 1;
  return jsonb_build_object(
    'obra_id', v_obra,
    'conductor_id', (select a.perfil_id from asignaciones a join perfiles p on p.id = a.perfil_id and p.rol = 'volquetero'
                      where a.equipo_id = p_equipo and a.vigencia && v_dia order by a.desde desc limit 1),
    'recibe', (select p.nombre from asignaciones a join perfiles p on p.id = a.perfil_id
                where a.equipo_id = p_equipo and a.vigencia && v_dia order by a.desde desc limit 1),
    -- Quien tenía permiso para esa máquina; si no, el encargado de esa obra.
    'despachador_id', coalesce(
      (select t.perfil_id from permisos_tanqueo t
        where t.equipo_id = p_equipo and t.vigencia && v_dia order by t.desde desc limit 1),
      (select a.perfil_id from asignaciones a join perfiles p on p.id = a.perfil_id and p.rol = 'combustible'
        where a.obra_id = v_obra and a.vigencia && v_dia order by a.desde desc limit 1)),
    'unidad', (select unidad from equipos where id = p_equipo),
    'lectura_antes', (select t.lectura from tanqueos t
                       where t.equipo_id = p_equipo and t.fecha < p_fecha and t.lectura is not null and t.estado <> 'anulado'
                       order by t.capturado_en desc limit 1),
    'lectura_despues', (select t.lectura from tanqueos t
                         where t.equipo_id = p_equipo and t.fecha > p_fecha and t.lectura is not null and t.estado <> 'anulado'
                         order by t.capturado_en limit 1),
    'viajes_dia', (select count(*) from viajes_material v
                    where v.equipo_id = p_equipo and v.fecha = p_fecha and v.estado <> 'anulado'),
    'tanqueos_dia', (select count(*) from tanqueos t
                      where t.equipo_id = p_equipo and t.fecha = p_fecha and t.estado <> 'anulado'));
end $$;
grant execute on function public.contexto_oficina(uuid, date) to authenticated;

-- Lo que comparten las dos: quién puede, que la opción esté encendida y la fecha.
create function public.revisar_creacion_admin(p_fecha date)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then raise exception 'Solo la administradora crea reportes desde el panel' using errcode = '42501'; end if;
  if not coalesce((param('controles_admin') #>> '{}')::boolean, false) then
    raise exception 'La opción de crear reportes desde el panel está apagada' using errcode = 'P0001';
  end if;
  if p_fecha is null then raise exception 'Escoja la fecha' using errcode = 'P0001'; end if;
  if p_fecha > fecha_local(now()) then raise exception 'Ese día no ha llegado' using errcode = 'P0001'; end if;
end $$;

-- p: {client_id, fecha, equipo_id, conductor_id, obra_id, material_id | material_otro, m3, cantera,
--     hora_cargue, hora_descargue ('HH:MM'), punto_cargue, punto_descargue, receptor_nombre, recibo,
--     observaciones}. Repetir el client_id no duplica. Puede haber varios viajes iguales en un día.
create function public.crear_viaje_admin(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id        uuid;
  v_fecha     date := (p ->> 'fecha')::date;
  v_cargue    timestamptz := (v_fecha + nullif(p ->> 'hora_cargue', '')::time) at time zone 'America/Bogota';
  v_descargue timestamptz := (v_fecha + nullif(p ->> 'hora_descargue', '')::time) at time zone 'America/Bogota';
  v_material  smallint := (p ->> 'material_id')::smallint;
  v_otro      text := nullif(trim(p ->> 'material_otro'), '');
begin
  if es_admin() then
    select id into v_id from viajes_material where client_id = (p ->> 'client_id')::uuid;
    if found then return v_id; end if;
  end if;
  perform revisar_creacion_admin(v_fecha);
  if nullif(p ->> 'equipo_id', '') is null then raise exception 'Escoja la volqueta' using errcode = 'P0001'; end if;
  if nullif(p ->> 'obra_id', '') is null then raise exception 'Escoja la obra' using errcode = 'P0001'; end if;
  if not exists (select 1 from perfiles where id = nullif(p ->> 'conductor_id', '')::uuid and rol = 'volquetero') then
    raise exception 'Escoja un conductor de volqueta' using errcode = 'P0001';
  end if;
  if v_material is null and v_otro is null then raise exception 'Escoja el material' using errcode = 'P0001'; end if;
  if coalesce((p ->> 'm3')::numeric, 0) <= 0 then raise exception 'Escriba los m³ del viaje' using errcode = 'P0001'; end if;
  if nullif(trim(p ->> 'receptor_nombre'), '') is null then raise exception 'Escriba quién recibió' using errcode = 'P0001'; end if;
  if v_descargue < v_cargue then raise exception 'El descargue no puede ser antes del cargue' using errcode = 'P0001'; end if;
  if greatest(v_cargue, v_descargue) > now() then raise exception 'Esa hora no ha llegado' using errcode = 'P0001'; end if;

  insert into viajes_material (client_id, conductor_id, equipo_id, obra_id, fecha, material_id, material_otro, cantera, m3,
                               hora_cargue, hora_descargue, punto_cargue, punto_descargue, receptor_nombre, recibo,
                               observaciones, capturado_en, hecho_por)
  values ((p ->> 'client_id')::uuid, (p ->> 'conductor_id')::uuid, (p ->> 'equipo_id')::uuid, (p ->> 'obra_id')::uuid, v_fecha,
          v_material, case when v_material is null then v_otro end, nullif(trim(p ->> 'cantera'), ''), (p ->> 'm3')::numeric,
          v_cargue, v_descargue, nullif(trim(p ->> 'punto_cargue'), ''), nullif(trim(p ->> 'punto_descargue'), ''),
          trim(p ->> 'receptor_nombre'), nullif(trim(p ->> 'recibo'), ''), nullif(trim(p ->> 'observaciones'), ''),
          coalesce(v_descargue, v_cargue, v_fecha::timestamp at time zone 'America/Bogota'), auth.uid())
  returning id into v_id;
  return v_id;
end $$;
grant execute on function public.crear_viaje_admin(jsonb) to authenticated;

-- p: {client_id, fecha, hora ('HH:MM'), equipo_id (null = Bodega), obra_id, despachado_por, combustible, galones,
--     precio_galon, valor_cop, ciudad, lectura, recibo, entregado_a_nombre, pagado_hyn}.
create function public.crear_tanqueo_admin(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id       uuid;
  v_fecha    date := (p ->> 'fecha')::date;
  v_dia      timestamptz := v_fecha::timestamp at time zone 'America/Bogota';
  v_hora     timestamptz := (v_fecha + nullif(p ->> 'hora', '')::time) at time zone 'America/Bogota';
  v_equipo   uuid := nullif(p ->> 'equipo_id', '')::uuid;
  v_obra     uuid := nullif(p ->> 'obra_id', '')::uuid;
  v_galones  numeric := round((p ->> 'galones')::numeric, 3);
  v_precio   numeric := (p ->> 'precio_galon')::numeric;
  -- Bodega: no hay máquina, así que tampoco horómetro.
  v_lectura  numeric := case when v_equipo is not null then round((p ->> 'lectura')::numeric, 1) end;
  v_antes    numeric;
  v_despues  numeric;
  v_repetido boolean;
begin
  if es_admin() then
    select id into v_id from tanqueos where client_id = (p ->> 'client_id')::uuid;
    if found then return v_id; end if;
  end if;
  perform revisar_creacion_admin(v_fecha);
  if v_obra is null then raise exception 'Escoja la obra' using errcode = 'P0001'; end if;
  if not exists (select 1 from perfiles where id = nullif(p ->> 'despachado_por', '')::uuid) then
    raise exception 'Escoja quién despachó' using errcode = 'P0001';
  end if;
  if coalesce(v_galones, 0) <= 0 then raise exception 'Escriba los galones' using errcode = 'P0001'; end if;
  if coalesce(v_precio, 0) <= 0 then raise exception 'Escriba el precio del galón' using errcode = 'P0001'; end if;
  if nullif(trim(p ->> 'ciudad'), '') is null then raise exception 'Escriba la ciudad del combustible' using errcode = 'P0001'; end if;
  if nullif(trim(p ->> 'entregado_a_nombre'), '') is null then raise exception 'Escriba quién recibió' using errcode = 'P0001'; end if;
  if v_hora > now() then raise exception 'Esa hora no ha llegado' using errcode = 'P0001'; end if;

  -- Sin hora no se sabe el orden dentro del día: se compara con los otros días.
  if v_lectura is not null then
    select lectura into v_antes from tanqueos
     where equipo_id = v_equipo and lectura is not null and estado <> 'anulado' and capturado_en < coalesce(v_hora, v_dia)
     order by capturado_en desc limit 1;
    select lectura into v_despues from tanqueos
     where equipo_id = v_equipo and lectura is not null and estado <> 'anulado'
       and capturado_en >= coalesce(v_hora + interval '1 second', v_dia + interval '1 day')
     order by capturado_en limit 1;
    if v_lectura < v_antes then
      raise exception 'La lectura es menor que la del tanqueo anterior (%)', replace(trim_scale(v_antes)::text, '.', ',') using errcode = 'P0001';
    end if;
    if v_lectura > v_despues then
      raise exception 'La lectura es mayor que la del tanqueo siguiente (%)', replace(trim_scale(v_despues)::text, '.', ',') using errcode = 'P0001';
    end if;
  end if;

  -- Como en el celular: un recibo repetido se guarda y queda a revisar.
  v_repetido := exists (select 1 from tanqueos
                         where recibo_normal(recibo) = recibo_normal(p ->> 'recibo') and estado <> 'anulado' and obra_id = v_obra);

  insert into tanqueos (client_id, despachado_por, obra_id, equipo_id, fecha, lectura, combustible, galones, precio_galon,
                        valor_cop, ciudad, recibo, entregado_a_nombre, pagado_hyn, capturado_en, hecho_por, estado, motivo_revision)
  values ((p ->> 'client_id')::uuid, (p ->> 'despachado_por')::uuid, v_obra, v_equipo, v_fecha, v_lectura,
          (p ->> 'combustible')::tipo_combustible, v_galones, v_precio,
          coalesce((p ->> 'valor_cop')::numeric, round(v_galones * v_precio)), left(trim(p ->> 'ciudad'), 60),
          nullif(trim(p ->> 'recibo'), ''), trim(p ->> 'entregado_a_nombre'), (p ->> 'pagado_hyn')::boolean,
          coalesce(v_hora, v_dia), auth.uid(),
          case when v_repetido then 'a_revisar'::estado_reporte else 'enviado' end,
          case when v_repetido then 'recibo repetido en otro tanqueo de la obra' end)
  returning id into v_id;
  return v_id;
end $$;
grant execute on function public.crear_tanqueo_admin(jsonb) to authenticated;

-- Igual que en 20261229120000: el viaje y el tanqueo también dicen si se hicieron en la oficina.
create or replace function public.mis_reportes(p_dias int default 60)
returns jsonb language sql stable security definer set search_path = public as $$
  with r as (
    select 'control_diario' as tipo, c.client_id, c.fecha, c.capturado_en, c.equipo_id, c.obra_id, c.estado, c.motivo_revision,
           coalesce(nullif(trim(c.recibo), ''), 'H-' || lpad(c.numero::text, 4, '0')) as recibo,
           jsonb_build_object('lectura_inicial', c.lectura_inicial, 'lectura_final', c.lectura_final, 'trabajado', c.trabajado,
                              'hubo_standby', c.hubo_standby, 'observaciones', c.observaciones,
                              'hecho_en_oficina', c.hecho_por is not null) as datos
      from reportes_diarios c where c.operador_id = auth.uid() and c.fecha >= fecha_local(now()) - p_dias
    union all
    select 'preoperacional', p.client_id, p.fecha, p.capturado_en, p.equipo_id, p.obra_id, p.estado, p.motivo_revision, null,
           jsonb_build_object('concepto', p.concepto, 'lectura_inicial', p.lectura_inicial)
      from preoperacionales p where p.operador_id = auth.uid() and p.fecha >= fecha_local(now()) - p_dias
    union all
    select 'viaje', v.client_id, v.fecha, v.capturado_en, v.equipo_id, v.obra_id, v.estado, v.motivo_revision,
           coalesce(nullif(trim(v.recibo), ''), 'V-' || lpad(v.numero::text, 4, '0')),
           jsonb_build_object('material', coalesce(m.nombre, v.material_otro), 'm3', v.m3, 'origen', v.cantera,
                              'destino', v.punto_descargue, 'observaciones', v.observaciones,
                              'hecho_en_oficina', v.hecho_por is not null)
      from viajes_material v left join materiales m on m.id = v.material_id
     where v.conductor_id = auth.uid() and v.fecha >= fecha_local(now()) - p_dias
    union all
    select 'tanqueo', t.client_id, t.fecha, t.capturado_en, t.equipo_id, t.obra_id, t.estado, t.motivo_revision,
           coalesce(nullif(trim(t.recibo), ''), 'T-' || lpad(t.numero::text, 4, '0')),
           jsonb_build_object('combustible', t.combustible, 'galones', t.galones, 'precio_galon', t.precio_galon,
                              'valor_cop', t.valor_cop, 'lectura', t.lectura, 'ciudad', t.ciudad,
                              'hecho_en_oficina', t.hecho_por is not null)
      from tanqueos t where t.despachado_por = auth.uid() and t.fecha >= fecha_local(now()) - p_dias
  ), ultimos as (select * from r order by fecha desc, capturado_en desc limit 300)
  select coalesce(jsonb_agg(jsonb_build_object(
           'tipo', u.tipo, 'client_id', u.client_id, 'fecha', u.fecha, 'capturado_en', u.capturado_en,
           'equipo', e.codigo, 'unidad', e.unidad, 'obra', o.nombre, 'recibo', u.recibo, 'estado', u.estado,
           'nota_correccion', nota_correccion(u.estado, u.motivo_revision),
           'firmas', firmas_de_reporte(u.tipo, u.client_id)) || u.datos
         order by u.fecha desc, u.capturado_en desc), '[]')
    from ultimos u
    left join equipos e on e.id = u.equipo_id
    left join obras o on o.id = u.obra_id
   where exists (select 1 from perfiles where id = auth.uid() and activo)
$$;
