-- =============================================================================
-- HU-38 (S8): cada control diario, viaje y tanqueo tiene un número propio
--
-- Lo pone el servidor al recibir el reporte y no cambia: el mismo recibo sale
-- siempre con el mismo número. Cada tipo lleva su consecutivo, como los talonarios
-- de papel. Si el reporte trae número de recibo en papel (`recibo`), el
-- comprobante muestra ese.
--
-- También: horas de standby, que el recibo en papel trae y el celular no pedía.
-- La firma del conductor y la del encargado son adjuntos del reporte (categoría
-- 'firma', orden 2; la de quien recibe sigue en orden 1): no cambian la base.
-- =============================================================================

create sequence public.reportes_diarios_numero_seq as integer;
alter table public.reportes_diarios add column numero integer;
alter sequence public.reportes_diarios_numero_seq owned by public.reportes_diarios.numero;
create sequence public.viajes_material_numero_seq as integer;
alter table public.viajes_material add column numero integer;
alter sequence public.viajes_material_numero_seq owned by public.viajes_material.numero;
create sequence public.tanqueos_numero_seq as integer;
alter table public.tanqueos add column numero integer;
alter sequence public.tanqueos_numero_seq owned by public.tanqueos.numero;

-- Los reportes que ya existen se numeran del más viejo al más nuevo. Sin
-- disparadores: numerarlos no es una corrección y no va al historial.
do $$
declare
  t text;
begin
  foreach t in array array['reportes_diarios', 'viajes_material', 'tanqueos'] loop
    execute format('alter table public.%I disable trigger user', t);
    execute format('update public.%1$I r set numero = x.n
                      from (select id, row_number() over (order by fecha, capturado_en, id) n from public.%1$I) x
                     where x.id = r.id', t);
    execute format('alter table public.%I enable trigger user', t);
    execute format('select setval(%L, coalesce(max(numero), 0) + 1, false) from public.%I', 'public.' || t || '_numero_seq', t);
    execute format('alter table public.%I alter column numero set not null, add constraint %I unique (numero)', t, t || '_numero_key');
    execute format('revoke all on sequence public.%I from anon, authenticated', t || '_numero_seq');
  end loop;
end $$;

-- El número no lo elige nadie: ni el celular al enviar ni el panel al corregir.
-- Un reenvío (mismo client_id) conserva el suyo y no gasta otro.
create function public.numerar_reporte()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    new.numero := old.numero;
    return new;
  end if;
  execute format('select numero from public.%I where client_id = $1', tg_table_name) into new.numero using new.client_id;
  if new.numero is null then
    new.numero := nextval(format('public.%I', tg_table_name || '_numero_seq')::regclass);
  end if;
  return new;
end $$;

create trigger t85_numero before insert or update on public.reportes_diarios
  for each row execute function public.numerar_reporte();
create trigger t85_numero before insert or update on public.viajes_material
  for each row execute function public.numerar_reporte();
create trigger t85_numero before insert or update on public.tanqueos
  for each row execute function public.numerar_reporte();

-- Horas de standby. Sin tope en la columna: un dato raro nunca rechaza el
-- reporte (regla 3), se quita y queda a revisar.
alter table public.reportes_diarios add column horas_standby numeric;

create function public.revisar_horas_standby()
returns trigger language plpgsql set search_path = public as $$
begin
  if not new.hubo_standby then
    new.horas_standby := null;
  elsif new.horas_standby not between 0 and 24 then
    if tg_op = 'UPDATE' then
      raise exception 'Las horas de standby van de 0 a 24' using errcode = 'P0001';
    end if;
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'horas de standby: ' || new.horas_standby);
    new.horas_standby := null;
  else
    new.horas_standby := nullif(round(new.horas_standby, 1), 0);
  end if;
  return new;
end $$;

create trigger t27_standby before insert or update of hubo_standby, horas_standby on public.reportes_diarios
  for each row execute function public.revisar_horas_standby();

-- Igual que en 20261222160000, más el número.
create or replace view public.viajes_por_cobrar with (security_invoker = true) as
  select v.id, v.equipo_id, v.obra_id, v.fecha, v.recibo, v.m3, v.estado, v.cuenta_id, v.capturado_en,
         case when o.id is not null and lugar_normal(v.cantera) in ('OBRA', 'LA OBRA', 'MISMA OBRA', 'LA MISMA OBRA')
              then 'OBRA ' || lugar_normal(o.nombre)
              else lugar_normal(v.cantera) end as origen,
         lugar_normal(coalesce(nullif(trim(v.punto_descargue), ''), o.nombre)) as destino,
         coalesce(m.nombre, v.material_otro) as material,
         v.numero
    from viajes_material v
    left join obras o on o.id = v.obra_id
    left join materiales m on m.id = v.material_id;

-- Igual que antes, más las horas de standby.
CREATE OR REPLACE FUNCTION public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'horas_standby', 'novedades', 'novedad_otro',
                                       'actividad_id', 'actividad_otra', 'recibo', 'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id', 'datos_extra']
    when 'tanqueos'         then array['lectura', 'combustible', 'galones', 'precio_galon', 'valor_cop', 'recibo', 'pagado_hyn',
                                       'entregado_a_id', 'entregado_a_nombre', 'estado', 'motivo_revision', 'equipo_id', 'obra_id', 'datos_extra']
    when 'viajes_material'  then array['material_id', 'material_otro', 'cantera', 'm3', 'hora_cargue',
                                       'hora_descargue', 'punto_cargue', 'punto_descargue', 'receptor_nombre',
                                       'recibo', 'observaciones', 'estado', 'motivo_revision', 'obra_id', 'datos_extra']
    when 'preoperacionales' then array['lectura_inicial', 'estado', 'motivo_revision', 'obra_id']
  end;
  v_sets text;
  v_extra jsonb;
begin
  if not es_admin() then raise exception 'Solo la administradora corrige' using errcode = '42501'; end if;
  if v_permitidas is null then raise exception 'Tabla no corregible: %', p_tabla; end if;
  if nullif(trim(p_motivo), '') is null then raise exception 'El motivo es obligatorio'; end if;
  if exists (select 1 from jsonb_object_keys(p_cambios) k where k <> all (v_permitidas)) then
    raise exception 'Columnas no editables en %: %', p_tabla, p_cambios;
  end if;

  -- Los ítems configurables llegan solo con lo que cambió: se suman a lo ya
  -- respondido, y null borra esa respuesta.
  if p_cambios ? 'datos_extra' then
    if jsonb_typeof(p_cambios -> 'datos_extra') <> 'object' then
      raise exception 'Los ítems del formulario no llegaron bien' using errcode = 'P0001';
    end if;
    execute format('select datos_extra from public.%I where id = $1 for update', p_tabla) into v_extra using p_id;
    p_cambios := jsonb_set(p_cambios, '{datos_extra}',
                           jsonb_strip_nulls(coalesce(v_extra, '{}') || (p_cambios -> 'datos_extra')));
  end if;

  select string_agg(format('%I = r.%I', k, k), ', ') into v_sets from jsonb_object_keys(p_cambios) k;
  perform set_config('app.motivo', p_motivo, true);
  execute format('update public.%I t set %s from jsonb_populate_record(null::public.%I, $1) r where t.id = $2',
                 p_tabla, v_sets, p_tabla)
    using p_cambios, p_id;
  perform set_config('app.motivo', '', true);
end $function$;

-- Igual que antes: el detalle de la cuenta guarda también el número propio y las horas de standby.
CREATE OR REPLACE FUNCTION public.crear_cuenta_cobro(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id       uuid := (p ->> 'id')::uuid;
  v_obra     uuid := nullif(p ->> 'obra_id', '')::uuid;
  v_equipo   uuid := nullif(p ->> 'equipo_id', '')::uuid;
  v_desde    date := (p ->> 'desde')::date;
  v_hasta    date := (p ->> 'hasta')::date;
  v_numero   integer;
  v_r        jsonb;
  v_ids      uuid[];
  v_eq       equipos;
  v_n        integer;
  v_cantidad numeric;
  v_unitario numeric;
  v_detalle  jsonb;
  v_texto    text;
  v_filas    jsonb := '[]';
  v_total    numeric := 0;
  v_horas    uuid[] := '{}';
  v_viajes   uuid[] := '{}';
begin
  if not es_admin() then
    raise exception 'Solo la administradora hace cuentas de cobro' using errcode = '42501';
  end if;
  if v_id is null then raise exception 'La cuenta llegó sin identificador' using errcode = 'P0001'; end if;
  -- De a una: el consecutivo no se repite y dos cuentas no toman el mismo reporte.
  perform pg_advisory_xact_lock(hashtext('cuentas_cobro'));
  if exists (select 1 from cuentas_cobro where id = v_id) then return v_id; end if;

  if v_obra is null and v_equipo is null then
    raise exception 'Elija una obra o una máquina' using errcode = 'P0001';
  end if;
  if nullif(trim(p ->> 'cobrar_a'), '') is null then
    raise exception 'Escriba a quién se le cobra' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p -> 'renglones') is distinct from 'array' or jsonb_array_length(p -> 'renglones') = 0 then
    raise exception 'La cuenta no tiene nada que cobrar' using errcode = 'P0001';
  end if;

  for v_r in select * from jsonb_array_elements(p -> 'renglones') loop
    v_unitario := (v_r ->> 'valor_unitario')::numeric;
    if v_unitario is null or v_unitario < 0 then
      raise exception 'Falta el valor de un renglón' using errcode = 'P0001';
    end if;

    if v_r ->> 'tipo' = 'otro' then
      v_cantidad := (v_r ->> 'cantidad')::numeric;
      v_texto := nullif(trim(v_r ->> 'descripcion'), '');
      if v_texto is null or v_cantidad is null or v_cantidad <= 0 then
        raise exception 'Complete la descripción y la cantidad de cada renglón' using errcode = 'P0001';
      end if;
      v_filas := v_filas || jsonb_build_object('tipo', 'otro', 'descripcion', v_texto, 'cantidad', v_cantidad,
        'unidad', 'und', 'valor_unitario', v_unitario, 'valor', round(v_cantidad * v_unitario), 'detalle', '[]'::jsonb);
      v_total := v_total + round(v_cantidad * v_unitario);
      continue;
    end if;

    select array_agg(distinct x::uuid) into v_ids from jsonb_array_elements_text(v_r -> 'ids') x;
    select * into v_eq from equipos where id = (v_r ->> 'equipo_id')::uuid;
    if v_r ->> 'tipo' = 'horas' then
      perform 1 from reportes_diarios where id = any (v_ids) for update;
      select count(*), sum(d.trabajado),
             jsonb_agg(jsonb_build_object('fecha', d.fecha, 'recibo', d.recibo, 'numero', d.numero, 'inicial', d.lectura_inicial,
                                          'final', d.lectura_final, 'cantidad', d.trabajado, 'standby', d.hubo_standby,
                                          'horas_standby', d.horas_standby)
                       order by d.fecha, d.capturado_en)
        into v_n, v_cantidad, v_detalle
        from reportes_diarios d
       where d.id = any (v_ids) and d.equipo_id = v_eq.id and d.cuenta_id is null and d.estado <> 'anulado'
         and v_eq.unidad = 'h' and d.trabajado >= 0 and d.fecha between v_desde and v_hasta
         and (v_obra is null or d.obra_id = v_obra) and (v_equipo is null or d.equipo_id = v_equipo);
      v_texto := format('Horas de %s %s', v_eq.tipo, v_eq.codigo);
      v_horas := v_horas || v_ids;
    elsif v_r ->> 'tipo' = 'viajes' then
      perform 1 from viajes_material where id = any (v_ids) for update;
      select count(*), count(*),
             jsonb_agg(jsonb_build_object('fecha', v.fecha, 'recibo', v.recibo, 'numero', v.numero, 'material', v.material,
                                          'm3', v.m3, 'cantidad', 1)
                       order by v.fecha, v.capturado_en)
        into v_n, v_cantidad, v_detalle
        from viajes_por_cobrar v
       where v.id = any (v_ids) and v.equipo_id = v_eq.id and v.cuenta_id is null and v.estado <> 'anulado'
         and v.origen = v_r ->> 'origen' and v.destino = v_r ->> 'destino' and v.fecha between v_desde and v_hasta
         and (v_obra is null or v.obra_id = v_obra) and (v_equipo is null or v.equipo_id = v_equipo);
      v_texto := format('Viajes de %s %s: %s a %s', v_eq.tipo, v_eq.codigo, v_r ->> 'origen', v_r ->> 'destino');
      v_viajes := v_viajes || v_ids;
      insert into tarifas_viaje (origen, destino, valor) values (v_r ->> 'origen', v_r ->> 'destino', v_unitario)
      on conflict (origen, destino) do update set valor = excluded.valor;
    else
      raise exception 'Tipo de renglón desconocido' using errcode = 'P0001';
    end if;
    -- Lo que ella vio en pantalla es lo que se cobra, o no se cobra.
    if v_n = 0 or v_n is distinct from cardinality(v_ids) or v_cantidad is distinct from (v_r ->> 'cantidad')::numeric then
      raise exception 'Los reportes cambiaron mientras armaba la cuenta. Revísela otra vez.' using errcode = 'P0001';
    end if;
    v_filas := v_filas || jsonb_build_object('tipo', v_r ->> 'tipo', 'descripcion', v_texto, 'codigo', v_eq.codigo,
      'cantidad', v_cantidad, 'unidad', case v_r ->> 'tipo' when 'horas' then 'h' else 'viajes' end,
      'valor_unitario', v_unitario, 'valor', round(v_cantidad * v_unitario), 'detalle', v_detalle);
    v_total := v_total + round(v_cantidad * v_unitario);
  end loop;
  -- Un reporte en dos renglones se cobraría dos veces.
  if (select count(*) <> count(distinct x) from unnest(v_horas || v_viajes) x) then
    raise exception 'Hay un reporte repetido en la cuenta' using errcode = 'P0001';
  end if;

  select coalesce(max(numero) + 1, greatest(1, coalesce((p ->> 'numero')::integer, 1))) into v_numero from cuentas_cobro;
  insert into cuentas_cobro (id, numero, cobrar_a, nit, notas, obra_id, equipo_id, desde, hasta, renglones,
                             combustible, total, creada_por)
  values (v_id, v_numero, trim(p ->> 'cobrar_a'), nullif(trim(p ->> 'nit'), ''), nullif(trim(p ->> 'notas'), ''),
          v_obra, v_equipo, v_desde, v_hasta, v_filas, combustible_cuenta(v_desde, v_hasta, v_obra, v_equipo),
          v_total, auth.uid());

  perform set_config('app.motivo', format('Cuenta de cobro N.º %s', v_numero), true);
  update reportes_diarios set cuenta_id = v_id where id = any (v_horas);
  update viajes_material set cuenta_id = v_id where id = any (v_viajes);
  perform set_config('app.motivo', '', true);
  return v_id;
end $function$;
