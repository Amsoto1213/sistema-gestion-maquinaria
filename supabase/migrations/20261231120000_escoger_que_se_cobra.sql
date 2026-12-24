-- =============================================================================
-- HU-36 (decisión de Amilcar, 23-dic-2026): en la cuenta de cobro se marca uno por
-- uno cada control, viaje y tanqueo. Los tanqueos marcados suman al total con su
-- valor; reemplaza la decisión del 22-dic (combustible solo como información).
-- =============================================================================

alter table public.tanqueos add column cuenta_id uuid references public.cuentas_cobro (id);
comment on column public.tanqueos.cuenta_id is 'Última cuenta de cobro sin anular en la que va; null = sin cobrar (HU-36)';
create index tanqueos_cuenta_idx on public.tanqueos (cuenta_id) where cuenta_id is not null;
comment on column public.cuentas_cobro.reportes is
  'id de los controles diarios, viajes y tanqueos que cobra. Vacío en las anuladas antes del 23-dic-2026.';

-- Igual que antes, con los datos del tanqueo que cambian su valor.
CREATE OR REPLACE FUNCTION public.proteger_cobrado()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_fijos text[] := array['equipo_id', 'obra_id', 'fecha', 'lectura_inicial', 'lectura_final', 'cantera', 'punto_descargue', 'm3',
                            'combustible', 'galones', 'precio_galon', 'valor_cop'];
  v_antes jsonb;
  v_despues jsonb;
begin
  if tg_op = 'INSERT' then
    new.cuenta_id := null;
    return new;
  end if;
  if old.cuenta_id is null or new.cuenta_id is distinct from old.cuenta_id then return new; end if;
  v_antes := to_jsonb(old);
  v_despues := to_jsonb(new);
  if (new.estado = 'anulado' and old.estado <> 'anulado')
     or exists (select 1 from unnest(v_fijos) k where v_antes -> k is distinct from v_despues -> k) then
    raise exception 'Este reporte va en la cuenta de cobro N.º %. Anule la cuenta para corregirlo.',
      (select numero from cuentas_cobro where id = old.cuenta_id) using errcode = 'P0001';
  end if;
  return new;
end $function$;
create trigger t80_cobrado before insert or update on public.tanqueos
  for each row execute function public.proteger_cobrado();

-- Lo que vale un tanqueo: el valor escrito o galones por precio.
create function public.valor_tanqueo(t public.tanqueos)
returns numeric language sql immutable set search_path = public as $$
  select round(coalesce(t.valor_cop, t.galones * t.precio_galon))
$$;

-- Números de las cuentas sin anular en las que va un reporte.
create function public.cuentas_de(p_reporte uuid)
returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(numero order by numero), '[]') from cuentas_cobro where reportes @> array[p_reporte] and anulada_en is null
$$;

-- Igual que en 20261230120000, con cada reporte y los tanqueos.
create or replace function public.cobro_pendiente(p_desde date, p_hasta date, p_obra uuid default null, p_equipo uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then
    raise exception 'Solo la administradora hace cuentas de cobro' using errcode = '42501';
  end if;
  if p_obra is null and p_equipo is null then
    raise exception 'Elija una obra o una máquina' using errcode = 'P0001';
  end if;
  return jsonb_build_object(
    'renglones', (
      select coalesce(jsonb_agg(to_jsonb(r) order by r.tipo, r.codigo, r.origen, r.destino), '[]')
        from (
          select 'horas' as tipo, e.id as equipo_id, e.codigo, e.tipo as equipo, null as origen, null as destino,
                 sum(d.trabajado) as cantidad, max(tf.tarifa_hora) as valor_unitario,
                 count(*) as reportes, count(*) filter (where d.hubo_standby) as standby,
                 count(*) filter (where d.estado = 'a_revisar') as a_revisar, array_agg(d.id) as ids,
                 jsonb_agg(jsonb_build_object('id', d.id, 'fecha', d.fecha, 'recibo', d.recibo, 'numero', d.numero, 'cantidad', d.trabajado,
                                              'inicial', d.lectura_inicial, 'final', d.lectura_final, 'standby', d.hubo_standby,
                                              'a_revisar', d.estado = 'a_revisar', 'cuentas', cuentas_de(d.id))
                           order by d.fecha, d.capturado_en) as detalle
            from reportes_diarios d
            join equipos e on e.id = d.equipo_id
            left join tarifas_equipo tf on tf.equipo_id = e.id
           where d.fecha between p_desde and p_hasta and d.estado <> 'anulado'
             and e.unidad = 'h' and d.trabajado >= 0
             and (p_obra is null or d.obra_id = p_obra) and (p_equipo is null or d.equipo_id = p_equipo)
           group by e.id
          union all
          select 'viajes', e.id, e.codigo, e.tipo, v.origen, v.destino,
                 count(*), max(tv.valor), count(*), 0,
                 count(*) filter (where v.estado = 'a_revisar'), array_agg(v.id),
                 jsonb_agg(jsonb_build_object('id', v.id, 'fecha', v.fecha, 'recibo', v.recibo, 'numero', v.numero, 'cantidad', 1,
                                              'material', v.material, 'm3', v.m3,
                                              'a_revisar', v.estado = 'a_revisar', 'cuentas', cuentas_de(v.id))
                           order by v.fecha, v.capturado_en)
            from viajes_por_cobrar v
            join equipos e on e.id = v.equipo_id
            left join tarifas_viaje tv on tv.origen = v.origen and tv.destino = v.destino
           where v.fecha between p_desde and p_hasta and v.estado <> 'anulado'
             and (p_obra is null or v.obra_id = p_obra) and (p_equipo is null or v.equipo_id = p_equipo)
           group by e.id, v.origen, v.destino) r),
    -- Un renglón por máquina, o Bodega. Aparte de los otros: ninguno se cobra si ella no lo marca.
    'tanqueos', (
      select coalesce(jsonb_agg(to_jsonb(r) order by r.codigo nulls last), '[]')
        from (
          select 'combustible' as tipo, e.id as equipo_id, e.codigo, e.tipo as equipo, null as origen, null as destino,
                 sum(t.galones) as cantidad, null as valor_unitario, count(*) as reportes, 0 as standby,
                 count(*) filter (where t.estado = 'a_revisar') as a_revisar, array_agg(t.id) as ids,
                 jsonb_agg(jsonb_build_object('id', t.id, 'fecha', t.fecha, 'recibo', t.recibo, 'numero', t.numero, 'cantidad', t.galones,
                                              'combustible', t.combustible, 'precio', t.precio_galon, 'valor', valor_tanqueo(t),
                                              'pagado_hyn', t.pagado_hyn,
                                              'a_revisar', t.estado = 'a_revisar', 'cuentas', cuentas_de(t.id))
                           order by t.fecha, t.capturado_en) as detalle
            from tanqueos t
            left join equipos e on e.id = t.equipo_id
           where t.fecha between p_desde and p_hasta and t.estado <> 'anulado'
             and (p_obra is null or t.obra_id = p_obra) and (p_equipo is null or t.equipo_id = p_equipo)
           group by e.id) r),
    -- Solo para avisar: no impide volver a cobrarlos.
    'en_otras_cuentas', (
      select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'numero', x.numero, 'reportes', x.n) order by x.numero), '[]')
        from (
          select c.id, c.numero, count(*) as n
            from (select d.id from reportes_diarios d
                   where d.fecha between p_desde and p_hasta and d.estado <> 'anulado'
                     and (p_obra is null or d.obra_id = p_obra) and (p_equipo is null or d.equipo_id = p_equipo)
                  union all
                  select v.id from viajes_material v
                   where v.fecha between p_desde and p_hasta and v.estado <> 'anulado'
                     and (p_obra is null or v.obra_id = p_obra) and (p_equipo is null or v.equipo_id = p_equipo)
                  union all
                  select t.id from tanqueos t
                   where t.fecha between p_desde and p_hasta and t.estado <> 'anulado'
                     and (p_obra is null or t.obra_id = p_obra) and (p_equipo is null or t.equipo_id = p_equipo)) r
            join cuentas_cobro c on c.anulada_en is null and c.reportes @> array[r.id]
           group by c.id) x),
    'sin_horas', (
      select count(*) from reportes_diarios d join equipos e on e.id = d.equipo_id
       where d.fecha between p_desde and p_hasta and d.estado <> 'anulado'
         and e.unidad = 'h' and (d.trabajado is null or d.trabajado < 0)
         and (p_obra is null or d.obra_id = p_obra) and (p_equipo is null or d.equipo_id = p_equipo)),
    'combustible', combustible_cuenta(p_desde, p_hasta, p_obra, p_equipo),
    'siguiente', (select coalesce(max(numero), 0) + 1 from cuentas_cobro),
    'primera', not exists (select 1 from cuentas_cobro),
    'contratista', (select contratista from obras where id = p_obra));
end $$;

-- Igual que en 20261230120000, con los tanqueos marcados.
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
  v_tanqueos uuid[] := '{}';
  v_valor    numeric;
begin
  if not es_admin() then
    raise exception 'Solo la administradora hace cuentas de cobro' using errcode = '42501';
  end if;
  if v_id is null then raise exception 'La cuenta llegó sin identificador' using errcode = 'P0001'; end if;
  -- De a una: el consecutivo no se repite y no se guarda dos veces la misma cuenta.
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
    if v_r ->> 'tipo' = 'combustible' then
      -- Cada tanqueo se cobra por su propio valor. Sin equipo es Bodega.
      select array_agg(distinct x::uuid) into v_ids from jsonb_array_elements_text(v_r -> 'ids') x;
      v_eq := null;
      select * into v_eq from equipos where id = (v_r ->> 'equipo_id')::uuid;
      perform 1 from tanqueos where id = any (v_ids) for update;
      select count(*), sum(t.galones), sum(valor_tanqueo(t)),
             case when count(t.precio_galon) = count(*) and min(t.precio_galon) = max(t.precio_galon)
                   and round(sum(t.galones) * min(t.precio_galon)) = sum(valor_tanqueo(t)) then min(t.precio_galon) end,
             jsonb_agg(jsonb_build_object('fecha', t.fecha, 'recibo', t.recibo, 'numero', t.numero, 'combustible', t.combustible,
                                          'cantidad', t.galones, 'precio', t.precio_galon, 'valor', valor_tanqueo(t))
                       order by t.fecha, t.capturado_en)
        into v_n, v_cantidad, v_valor, v_unitario, v_detalle
        from tanqueos t
       where t.id = any (v_ids) and t.equipo_id is not distinct from v_eq.id and t.estado <> 'anulado' and valor_tanqueo(t) > 0
         and t.fecha between v_desde and v_hasta
         and (v_obra is null or t.obra_id = v_obra) and (v_equipo is null or t.equipo_id = v_equipo);
      if v_n = 0 or v_n is distinct from cardinality(v_ids) or v_cantidad is distinct from (v_r ->> 'cantidad')::numeric
         or v_valor is distinct from (v_r ->> 'valor')::numeric then
        raise exception 'Los tanqueos cambiaron mientras armaba la cuenta. Revísela otra vez.' using errcode = 'P0001';
      end if;
      v_tanqueos := v_tanqueos || v_ids;
      v_filas := v_filas || jsonb_build_object('tipo', 'combustible',
        'descripcion', case when v_eq.id is null then 'Combustible para Bodega' else format('Combustible de %s %s', v_eq.tipo, v_eq.codigo) end,
        'codigo', v_eq.codigo, 'cantidad', v_cantidad, 'unidad', 'gal', 'valor_unitario', v_unitario, 'valor', v_valor, 'detalle', v_detalle);
      v_total := v_total + v_valor;
      continue;
    end if;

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
       where d.id = any (v_ids) and d.equipo_id = v_eq.id and d.estado <> 'anulado'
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
       where v.id = any (v_ids) and v.equipo_id = v_eq.id and v.estado <> 'anulado'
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
  if (select count(*) <> count(distinct x) from unnest(v_horas || v_viajes || v_tanqueos) x) then
    raise exception 'Hay un reporte repetido en la cuenta' using errcode = 'P0001';
  end if;

  select coalesce(max(numero) + 1, greatest(1, coalesce((p ->> 'numero')::integer, 1))) into v_numero from cuentas_cobro;
  insert into cuentas_cobro (id, numero, cobrar_a, nit, notas, obra_id, equipo_id, desde, hasta, renglones,
                             combustible, total, creada_por, reportes)
  values (v_id, v_numero, trim(p ->> 'cobrar_a'), nullif(trim(p ->> 'nit'), ''), nullif(trim(p ->> 'notas'), ''),
          v_obra, v_equipo, v_desde, v_hasta, v_filas, combustible_cuenta(v_desde, v_hasta, v_obra, v_equipo),
          v_total, auth.uid(), v_horas || v_viajes || v_tanqueos);

  perform set_config('app.motivo', format('Cuenta de cobro N.º %s', v_numero), true);
  update reportes_diarios set cuenta_id = v_id where id = any (v_horas);
  update viajes_material set cuenta_id = v_id where id = any (v_viajes);
  update tanqueos set cuenta_id = v_id where id = any (v_tanqueos);
  perform set_config('app.motivo', '', true);
  return v_id;
end $function$;

-- Igual que en 20261230120000, con los tanqueos.
create or replace function public.anular_cuenta_cobro(p_id uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_numero integer;
begin
  if not es_admin() then
    raise exception 'Solo la administradora anula cuentas de cobro' using errcode = '42501';
  end if;
  if nullif(trim(p_motivo), '') is null then
    raise exception 'El motivo es obligatorio' using errcode = 'P0001';
  end if;
  perform set_config('app.motivo', trim(p_motivo), true);
  update cuentas_cobro set anulada_en = now(), motivo_anulacion = trim(p_motivo)
   where id = p_id and anulada_en is null
  returning numero into v_numero;
  if v_numero is null then
    raise exception 'Esa cuenta no existe o ya está anulada' using errcode = 'P0001';
  end if;
  perform set_config('app.motivo', format('Se anuló la cuenta de cobro N.º %s', v_numero), true);
  update reportes_diarios r set cuenta_id = ultima_cuenta(r.id) where r.cuenta_id = p_id;
  update viajes_material r set cuenta_id = ultima_cuenta(r.id) where r.cuenta_id = p_id;
  update tanqueos r set cuenta_id = ultima_cuenta(r.id) where r.cuenta_id = p_id;
  perform set_config('app.motivo', '', true);
end $$;
