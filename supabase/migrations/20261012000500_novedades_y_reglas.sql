-- =============================================================================
-- 0500 · Novedades, alertas y reglas del servidor
-- =============================================================================

-- Novedades del preoperacional --------------------------------------------------------
-- Cada ítem en M abre una novedad. Si el mismo ítem del mismo equipo ya tiene una
-- abierta, se reutiliza (el operador lo reporta cada día hasta que lo arreglen).
create table public.novedades (
  id                        uuid primary key default gen_random_uuid(),
  equipo_id                 uuid not null references public.equipos (id),
  plantilla_item_id         uuid not null references public.plantilla_items (id),
  preoperacional_id         uuid not null references public.preoperacionales (id),  -- donde se abrió
  ultimo_preoperacional_id  uuid references public.preoperacionales (id),
  veces_reportada           int not null default 1,
  critico                   boolean not null,
  descripcion               text,
  estado                    public.estado_novedad not null default 'abierta',
  abierta_en                timestamptz not null,
  vence_en                  timestamptz,           -- RESTR.: abierta_en + plazo; crítica: null (bloquea)
  alerta_vencida_en         timestamptz,
  orden_trabajo             text,
  mecanico_id               uuid references public.perfiles (id),
  mecanico_nombre           text,
  corregida_en              timestamptz,
  cerrada_por               uuid references public.perfiles (id),
  cerrada_en                timestamptz,
  check (estado = 'abierta' or (orden_trabajo is not null and cerrada_en is not null))
);
create unique index novedades_una_abierta_uk on public.novedades (equipo_id, plantilla_item_id)
  where estado = 'abierta';
create index novedades_abiertas_idx on public.novedades (equipo_id) where estado = 'abierta';

-- Alertas para la bandeja del panel (Realtime) ----------------------------------------
create table public.alertas (
  id                 bigint generated always as identity primary key,
  tipo               public.tipo_alerta not null,
  equipo_id          uuid not null references public.equipos (id),
  preoperacional_id  uuid references public.preoperacionales (id),
  novedad_id         uuid references public.novedades (id),
  mensaje            text not null,
  creada_en          timestamptz not null default now(),
  vista_en           timestamptz,
  vista_por          uuid references public.perfiles (id)
);
create index alertas_sin_ver_idx on public.alertas (creada_en desc) where vista_en is null;

-- Estado del equipo ---------------------------------------------------------------------
create function public.prioridad_estado(p public.estado_equipo)
returns int language sql immutable set search_path = public as $$
  select case p when 'fuera_servicio' then 6 when 'no_apto' then 5 when 'mantenimiento' then 4
                when 'varado' then 3 when 'restringido' then 2 else 1 end
$$;

create function public.estado_calculado(p_equipo uuid, p_manual public.estado_equipo)
returns public.estado_equipo language sql stable security definer set search_path = public as $$
  with por_novedad as (
    select case
      when exists (select 1 from novedades where equipo_id = p_equipo and estado = 'abierta' and critico)
        then 'no_apto'::estado_equipo
      when exists (select 1 from novedades where equipo_id = p_equipo and estado = 'abierta')
        then 'restringido'::estado_equipo
      else 'operativo'::estado_equipo end as e
  )
  select case when prioridad_estado(p_manual) >= prioridad_estado(e) then p_manual else e end
  from por_novedad
$$;

create function public.recalcular_estado_equipo(p_equipo uuid)
returns void language sql security definer set search_path = public as $$
  update equipos set estado = estado_calculado(id, estado_manual) where id = p_equipo
$$;

create function public.equipos_estado_manual()
returns trigger language plpgsql set search_path = public as $$
begin
  new.estado := estado_calculado(new.id, new.estado_manual);
  return new;
end $$;
create trigger t20_estado before insert or update of estado_manual on public.equipos
  for each row execute function public.equipos_estado_manual();

-- Lecturas -----------------------------------------------------------------------------
-- Último final reportado del equipo antes de una fecha (o la lectura base).
create function public.lectura_anterior(p_equipo uuid, p_fecha date)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(
    (select lectura_final from reportes_diarios
      where equipo_id = p_equipo and fecha < p_fecha and estado <> 'anulado'
      order by fecha desc, capturado_en desc limit 1),
    (select lectura_base from equipos where id = p_equipo))
$$;

create function public.actualizar_ultima_lectura()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update equipos e set (ultima_lectura, ultima_lectura_en) = (
    select coalesce(r.lectura_final, e.lectura_base), r.fecha
    from (select 1) x
    left join lateral (
      select lectura_final, fecha from reportes_diarios
       where equipo_id = e.id and estado <> 'anulado'
       order by fecha desc, capturado_en desc limit 1) r on true)
  where e.id = new.equipo_id;
  return null;
end $$;

-- Contexto de todo reporte de campo ------------------------------------------------------
-- tg_argv[0] = columna de la persona; tg_argv[1] = 'equipo' si el equipo sale de
-- la asignación; tg_argv[2] = 'revision' si la tabla tiene estado/motivo_revision;
-- tg_argv[3] = 'obra_libre' si la persona elige la obra (volquetas: 1 o más obras).
-- Con obra libre se respeta la obra enviada si existe y está activa; si no, la de la asignación.
-- Con sesión de servicio (auth.uid() nulo: importaciones, pruebas) respeta lo enviado.
create function public.fijar_contexto_reporte()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_col      text    := tg_argv[0];
  v_equipo   boolean := tg_argv[1] = 'equipo';
  v_revision boolean := coalesce(tg_argv[2], '') = 'revision';
  v_libre    boolean := coalesce(tg_argv[3], '') = 'obra_libre';
  v_obra_ok  boolean;
  v_uid      uuid    := auth.uid();
  v_asig     asignaciones;
  v_set      jsonb;
  v_motivos  text[]  := '{}';
begin
  if v_uid is null then
    return new;
  end if;

  v_set := jsonb_build_object(v_col, v_uid, 'recibido_en', now(),
                              'fecha', fecha_local(new.capturado_en));

  if new.capturado_en > now() + interval '10 minutes' then
    v_motivos := v_motivos || 'hora del celular adelantada'::text;
  end if;

  select * into v_asig from asignaciones
   where perfil_id = v_uid and vigencia @> new.capturado_en limit 1;
  v_obra_ok := v_libre and exists (select 1 from obras o
                                     where o.id = (to_jsonb(new) ->> 'obra_id')::uuid and o.activa);
  if found then
    if not v_obra_ok then
      v_set := v_set || jsonb_build_object('obra_id', v_asig.obra_id);
    end if;
    if v_equipo then
      v_set := v_set || jsonb_build_object('equipo_id', v_asig.equipo_id);
    end if;
  else
    -- Se conserva lo que mandó el celular (su asignación en caché) y se revisa.
    v_motivos := v_motivos || 'sin asignación vigente a la hora de captura'::text;
  end if;

  if v_revision then
    v_set := v_set || jsonb_build_object(
      'estado', case when cardinality(v_motivos) > 0 then 'a_revisar' else 'enviado' end,
      'motivo_revision', nullif(array_to_string(v_motivos, '; '), ''));
  end if;

  new := jsonb_populate_record(new, v_set);
  return new;
end $$;

create trigger t10_contexto before insert on public.preoperacionales
  for each row execute function public.fijar_contexto_reporte('operador_id', 'equipo', 'revision');
create trigger t10_contexto before insert on public.reportes_diarios
  for each row execute function public.fijar_contexto_reporte('operador_id', 'equipo', 'revision');
create trigger t10_contexto before insert on public.tanqueos
  for each row execute function public.fijar_contexto_reporte('despachado_por', 'obra', 'revision');
create trigger t10_contexto before insert on public.viajes_material
  for each row execute function public.fijar_contexto_reporte('conductor_id', 'equipo', 'revision', 'obra_libre');
create trigger t10_contexto before insert on public.solicitudes_combustible
  for each row execute function public.fijar_contexto_reporte('solicitante_id', 'equipo', '');

-- Reglas del preoperacional (cabecera) ------------------------------------------------------
create function public.reglas_preoperacional()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_familia familia_formato;
  v_perfil  perfiles;
begin
  new.lectura_esperada := lectura_anterior(new.equipo_id, new.fecha);
  if new.lectura_esperada is not null and new.lectura_inicial is distinct from new.lectura_esperada then
    new.lectura_corregida := true;
  end if;
  if new.lectura_corregida then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'lectura inicial corregida por el operador');
  end if;

  select * into v_perfil from perfiles where id = new.operador_id;
  new.licencia_numero := v_perfil.licencia_numero;
  new.licencia_vence  := v_perfil.licencia_vence;

  select te.familia into v_familia from equipos e join tipos_equipo te on te.codigo = e.tipo where e.id = new.equipo_id;
  if v_familia is null then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'equipo menor: no lleva preoperacional');
  elsif not exists (select 1 from plantillas_inspeccion where id = new.plantilla_id and familia = v_familia) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'plantilla de otra familia de equipo');
  end if;

  if exists (select 1 from preoperacionales
              where equipo_id = new.equipo_id and fecha = new.fecha and estado <> 'anulado') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'ya hay un preoperacional de este equipo hoy');
  end if;
  return new;
end $$;
create trigger t20_reglas before insert on public.preoperacionales
  for each row execute function public.reglas_preoperacional();

-- Enviar preoperacional (cabecera + ítems en una transacción, idempotente) ----------------
-- p = { client_id, equipo_id, plantilla_id, capturado_en, lectura_inicial,
--       lectura_corregida, turno, items: [{ client_id, plantilla_item_id, calificacion, observacion }] }
create function public.enviar_preoperacional(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_rol       rol_usuario := mi_rol();
  v_existente preoperacionales;
  v_pre       preoperacionales;
  v_crit_m    int;
  v_m         int;
  v_faltan    int;
  v_sin_obs   int;
  v_concepto  concepto_preop;
  v_plazo     interval := make_interval(hours => coalesce((param('plazo_restr_horas') #>> '{}')::int, 72));
  v_item      record;
  v_nov       novedades;
  v_lista     text;
begin
  if v_rol is null or v_rol not in ('operador', 'volquetero') then
    raise exception 'Solo operadores y conductores envían preoperacional' using errcode = '42501';
  end if;

  select * into v_existente from preoperacionales where client_id = (p ->> 'client_id')::uuid;
  if found then
    return jsonb_build_object('id', v_existente.id, 'concepto', v_existente.concepto,
                              'estado', v_existente.estado, 'duplicado', true);
  end if;

  -- Ítems recibidos, unidos a la plantilla (los de otra plantilla son error del cliente)
  if to_regclass('pg_temp._items') is not null then drop table pg_temp._items; end if;
  create temp table _items on commit drop as
    select (i ->> 'client_id')::uuid             as client_id,
           pi.id                                 as plantilla_item_id,
           (i ->> 'calificacion')::calificacion  as calificacion,
           nullif(trim(i ->> 'observacion'), '') as observacion,
           pi.critico, pi.numero, pi.texto
    from jsonb_array_elements(p -> 'items') i
    left join plantilla_items pi
      on pi.id = (i ->> 'plantilla_item_id')::uuid and pi.plantilla_id = (p ->> 'plantilla_id')::uuid;
  if exists (select 1 from _items where plantilla_item_id is null) then
    raise exception 'Hay ítems que no pertenecen a la plantilla %', p ->> 'plantilla_id';
  end if;

  select count(*) filter (where calificacion = 'M' and critico),
         count(*) filter (where calificacion = 'M'),
         count(*) filter (where calificacion = 'M' and observacion is null)
    into v_crit_m, v_m, v_sin_obs
  from _items;
  v_concepto := case when v_crit_m > 0 then 'NO_APTO' when v_m > 0 then 'RESTR' else 'APTO' end;

  insert into preoperacionales (client_id, operador_id, equipo_id, fecha, plantilla_id,
                                lectura_inicial, lectura_corregida, concepto, turno, capturado_en)
  values ((p ->> 'client_id')::uuid, auth.uid(), (p ->> 'equipo_id')::uuid,
          fecha_local((p ->> 'capturado_en')::timestamptz), (p ->> 'plantilla_id')::uuid,
          (p ->> 'lectura_inicial')::numeric, coalesce((p ->> 'lectura_corregida')::boolean, false),
          v_concepto, p ->> 'turno', (p ->> 'capturado_en')::timestamptz)
  returning * into v_pre;

  insert into preoperacional_items (client_id, preoperacional_id, plantilla_item_id, calificacion, observacion)
  select client_id, v_pre.id, plantilla_item_id, calificacion, observacion from _items;

  -- Completo contra los ítems que aplican a ESTE equipo (el trigger pudo cambiar el equipo)
  select count(*) into v_faltan
  from items_aplicables(v_pre.plantilla_id, v_pre.equipo_id) a
  where not exists (select 1 from _items i where i.plantilla_item_id = a.id);
  if v_faltan > 0 or v_sin_obs > 0 then
    update preoperacionales
       set estado = 'a_revisar',
           motivo_revision = sumar_motivo(motivo_revision, concat_ws('; ',
             case when v_faltan  > 0 then v_faltan  || ' ítems sin calificar' end,
             case when v_sin_obs > 0 then v_sin_obs || ' ítems en M sin observación' end))
     where id = v_pre.id
    returning * into v_pre;
  end if;

  -- Novedades: una por ítem en M (reutiliza la abierta del mismo ítem y equipo)
  for v_item in select * from _items where calificacion = 'M' order by numero loop
    update novedades
       set ultimo_preoperacional_id = v_pre.id, veces_reportada = veces_reportada + 1,
           descripcion = coalesce(v_item.observacion, descripcion)
     where equipo_id = v_pre.equipo_id and plantilla_item_id = v_item.plantilla_item_id and estado = 'abierta'
    returning * into v_nov;
    if not found then
      insert into novedades (equipo_id, plantilla_item_id, preoperacional_id, ultimo_preoperacional_id,
                             critico, descripcion, abierta_en, vence_en)
      values (v_pre.equipo_id, v_item.plantilla_item_id, v_pre.id, v_pre.id, v_item.critico,
              v_item.observacion, v_pre.capturado_en,
              case when v_item.critico then null else v_pre.capturado_en + v_plazo end);
    end if;
  end loop;

  if v_concepto <> 'APTO' then
    select string_agg(numero || '. ' || texto, ' · ' order by numero) into v_lista
      from _items where calificacion = 'M';
    insert into alertas (tipo, equipo_id, preoperacional_id, mensaje)
    values (case when v_concepto = 'NO_APTO' then 'no_apto' else 'restringido' end::tipo_alerta,
            v_pre.equipo_id, v_pre.id, v_lista);
    perform recalcular_estado_equipo(v_pre.equipo_id);
  end if;

  return jsonb_build_object('id', v_pre.id, 'concepto', v_pre.concepto,
                            'estado', v_pre.estado, 'duplicado', false);
end $$;

-- Reglas del control diario -----------------------------------------------------------------
create function public.reglas_reporte_diario()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_unidad  unidad_lectura;
  v_max     numeric := coalesce((param('max_horas_dia') #>> '{}')::numeric, 24);
  v_exigir  boolean := coalesce((param('exigir_preoperacional') #>> '{}')::boolean, false);
  v_pre     preoperacionales;
begin
  new.lectura_inicial := lectura_anterior(new.equipo_id, new.fecha);
  select unidad into v_unidad from equipos where id = new.equipo_id;

  if new.lectura_inicial is not null then
    if new.lectura_final < new.lectura_inicial then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision, 'lectura final menor que la anterior');
    elsif v_unidad = 'h' and new.lectura_final - new.lectura_inicial > v_max then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision, 'más de ' || v_max || ' h en un día');
    end if;
  end if;

  if exists (select 1 from reportes_diarios
              where operador_id = new.operador_id and fecha = new.fecha and estado <> 'anulado') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'ya hay un control diario de este operador hoy');
  end if;

  select * into v_pre from preoperacionales
   where equipo_id = new.equipo_id and fecha = new.fecha and estado <> 'anulado'
   order by (estado = 'enviado') desc, capturado_en limit 1;
  if found then
    new.preoperacional_id := v_pre.id;
    if v_pre.concepto = 'NO_APTO'
       and (cardinality(new.novedades) = 0
            or not new.novedades <@ array['varado', 'mantenimiento']::novedad_diaria[]) then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision,
        'equipo No apto: solo admite novedad varado o mantenimiento');
    end if;
  elsif v_exigir then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin preoperacional del día');
  end if;
  return new;
end $$;
create trigger t20_reglas before insert on public.reportes_diarios
  for each row execute function public.reglas_reporte_diario();
create trigger t30_ultima_lectura after insert or update of lectura_final, estado on public.reportes_diarios
  for each row execute function public.actualizar_ultima_lectura();

-- Reglas del tanqueo y cierre de solicitudes ----------------------------------------------------
create function public.reglas_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.lectura is null and exists (
       select 1 from equipos e join tipos_equipo te on te.codigo = e.tipo
        where e.id = new.equipo_id and te.clase = 'mayor') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'equipo mayor sin horómetro o km');
  end if;
  return new;
end $$;
create trigger t20_reglas before insert on public.tanqueos
  for each row execute function public.reglas_tanqueo();

create function public.cerrar_solicitudes_por_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update solicitudes_combustible
     set estado = 'atendida', atendida_por_tanqueo_id = new.id, atendida_en = new.capturado_en
   where equipo_id = new.equipo_id and estado = 'pendiente' and capturado_en <= new.capturado_en;
  return null;
end $$;
create trigger t30_cerrar_solicitudes after insert on public.tanqueos
  for each row execute function public.cerrar_solicitudes_por_tanqueo();

-- Reglas del viaje -----------------------------------------------------------------------------
create function public.reglas_viaje()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.material_id is null and nullif(trim(new.material_otro), '') is null then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin material');
  end if;
  if new.hora_descargue < new.hora_cargue then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'descargue antes del cargue');
  end if;
  return new;
end $$;
create trigger t20_reglas before insert on public.viajes_material
  for each row execute function public.reglas_viaje();

-- Acciones de la administradora --------------------------------------------------------------------
create function public.firma_vigente()
returns uuid language plpgsql stable security definer set search_path = public as $$
declare
  v_id uuid;
begin
  select id into v_id from firmas where perfil_id = auth.uid() and vigente;
  if v_id is null then
    raise exception 'Primero guarde su firma en el perfil' using errcode = 'P0002';
  end if;
  return v_id;
end $$;

-- Vo.Bo. en lote. p_autorizado_en: hora real si autorizó un RESTR. por teléfono.
create function public.dar_vobo_preoperacionales(p_ids uuid[], p_autorizado_en timestamptz default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid;
  v_n     int;
begin
  if not es_admin() then raise exception 'Solo la administradora da Vo.Bo.' using errcode = '42501'; end if;
  v_firma := firma_vigente();
  update preoperacionales
     set vobo_por = auth.uid(), vobo_en = now(), vobo_firma_id = v_firma,
         autorizado_en = case when concepto = 'RESTR' then p_autorizado_en end
   where id = any (p_ids) and vobo_en is null and estado <> 'anulado';
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create function public.firmar_reportes_diarios(p_ids uuid[])
returns int language plpgsql security definer set search_path = public as $$
declare
  v_firma uuid;
  v_n     int;
begin
  if not es_admin() then raise exception 'Solo la administradora firma' using errcode = '42501'; end if;
  v_firma := firma_vigente();
  update reportes_diarios
     set firmado_por = auth.uid(), firmado_en = now(), firma_id = v_firma
   where id = any (p_ids) and firmado_en is null and estado <> 'anulado';
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Cerrar una novedad con su orden de trabajo; libera el equipo si era la última.
create function public.cerrar_novedad(p_id uuid, p_orden_trabajo text, p_mecanico_nombre text,
                                      p_corregida_en timestamptz default now(), p_mecanico_id uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_equipo uuid;
begin
  if not es_admin() then raise exception 'Solo la administradora cierra novedades' using errcode = '42501'; end if;
  if nullif(trim(p_orden_trabajo), '') is null then raise exception 'Falta la orden de trabajo'; end if;
  update novedades
     set estado = 'cerrada', orden_trabajo = p_orden_trabajo, mecanico_nombre = p_mecanico_nombre,
         mecanico_id = p_mecanico_id, corregida_en = p_corregida_en,
         cerrada_por = auth.uid(), cerrada_en = now()
   where id = p_id and estado = 'abierta'
  returning equipo_id into v_equipo;
  if v_equipo is null then raise exception 'Novedad inexistente o ya cerrada'; end if;
  perform recalcular_estado_equipo(v_equipo);
end $$;

-- Job programado (pg_cron): alerta una vez por cada novedad RESTR. vencida.
create function public.marcar_novedades_vencidas()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_n int;
begin
  with vencidas as (
    update novedades n set alerta_vencida_en = now()
     where estado = 'abierta' and not critico and vence_en < now() and alerta_vencida_en is null
    returning n.id, n.equipo_id, n.plantilla_item_id, n.vence_en
  )
  insert into alertas (tipo, equipo_id, novedad_id, mensaje)
  select 'novedad_vencida', v.equipo_id, v.id,
         'Venció el plazo de corrección: ' || pi.numero || '. ' || pi.texto
  from vencidas v join plantilla_items pi on pi.id = v.plantilla_item_id;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Datos que la app de campo guarda para trabajar sin señal (HU-17) ---------------------------------
create function public.datos_campo()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_perfil perfiles;
  v_asig   asignaciones;
  v_fam    familia_formato;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario inactivo o sin perfil' using errcode = '42501'; end if;
  select * into v_asig from asignaciones where perfil_id = v_perfil.id and vigencia @> now();
  select te.familia into v_fam from equipos e join tipos_equipo te on te.codigo = e.tipo where e.id = v_asig.equipo_id;

  return jsonb_build_object(
    'generado_en', now(),
    'perfil', to_jsonb(v_perfil) - 'creado_en' - 'actualizado_en',
    'asignacion', case when v_asig.id is null then null else jsonb_build_object(
        'id', v_asig.id, 'desde', v_asig.desde,
        'obra', (select jsonb_build_object('id', o.id, 'nombre', o.nombre) from obras o where o.id = v_asig.obra_id),
        'equipo', (select to_jsonb(e) - 'creado_en' - 'actualizado_en' || jsonb_build_object('familia', v_fam)
                     from equipos e where e.id = v_asig.equipo_id)) end,
    -- Encargado de combustible: equipos activos con su operador vigente (para "Entregado a")
    'equipos', case when v_perfil.rol = 'combustible' then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', e.id, 'codigo', e.codigo, 'tipo', e.tipo, 'clase', te.clase, 'placa', e.placa,
                 'unidad', e.unidad, 'ultima_lectura', e.ultima_lectura,
                 'operador_id', a.perfil_id, 'operador_nombre', pf.nombre) order by e.codigo), '[]')
        from equipos e
        join tipos_equipo te on te.codigo = e.tipo
        left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
        left join perfiles pf on pf.id = a.perfil_id
        where e.activo) end,
    'plantilla', case when v_fam is null or v_perfil.rol not in ('operador', 'volquetero') then null else (
        select jsonb_build_object('id', pl.id, 'familia', pl.familia, 'version', pl.version,
                 'codigo_formato', pl.codigo_formato, 'titulo', pl.titulo,
                 'items', (select jsonb_agg(to_jsonb(i) - 'plantilla_id' order by i.numero)
                             from items_aplicables(pl.id, v_asig.equipo_id) i))
        from plantillas_inspeccion pl where pl.familia = v_fam and pl.activa) end,
    'materiales', case when v_perfil.rol = 'volquetero' then (
        select jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by nombre)
        from materiales where activo) end,
    -- Conductor de volqueta: elige la obra de cada viaje
    'obras', case when v_perfil.rol = 'volquetero' then (
        select jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by nombre)
        from obras where activa) end,
    'solicitudes_pendientes', case when v_perfil.rol = 'combustible' then (
        select coalesce(jsonb_agg(to_jsonb(s) order by s.capturado_en), '[]')
        from solicitudes_combustible s where s.estado = 'pendiente' and s.obra_id = v_asig.obra_id) end,
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;
