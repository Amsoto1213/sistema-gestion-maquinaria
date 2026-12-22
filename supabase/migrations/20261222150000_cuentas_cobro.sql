-- =============================================================================
-- HU-36 (S7): cuentas de cobro
--
-- Se arma con las horas y los viajes de una obra o una máquina en unas fechas.
--   * cobro_pendiente: lo que falta por cobrar, agrupado (horas por máquina;
--     viajes por máquina y recorrido), con el valor hora de tarifas_equipo y el
--     valor por viaje de tarifas_viaje. No guarda nada.
--   * crear_cuenta_cobro: la cierra. Los valores quedan congelados en la cuenta
--     y sus reportes marcados (cuenta_id), para no cobrarlos dos veces. Las
--     cantidades las suma el servidor desde los reportes, no el panel.
--   * anular_cuenta_cobro: con motivo; sus reportes quedan libres. El número no
--     se vuelve a usar.
--   * El combustible va solo como información: ni suma ni descuenta (22-dic).
--   * Un reporte cobrado no se corrige en lo que se cobró sin anular la cuenta.
-- =============================================================================

create table public.tarifas_viaje (
  id             uuid primary key default gen_random_uuid(),
  origen         text not null,
  destino        text not null,
  valor          numeric(12,0) not null check (valor >= 0),
  actualizado_en timestamptz not null default now(),
  unique (origen, destino)
);
comment on table public.tarifas_viaje is
  'Valor por viaje de cada recorrido (HU-36). Se recuerda el último que se cobró. Solo admin.';
alter table public.tarifas_viaje enable row level security;
revoke all on public.tarifas_viaje from anon;
create policy solo_admin on public.tarifas_viaje for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
create trigger t_actualizado before update on public.tarifas_viaje
  for each row execute function public.tocar_actualizado_en();

create table public.cuentas_cobro (
  id               uuid primary key,             -- lo genera el panel: reenviar no duplica
  numero           integer not null unique check (numero > 0),
  cobrar_a         text not null check (char_length(trim(cobrar_a)) between 1 and 120),
  nit              text check (char_length(nit) <= 30),
  notas            text check (char_length(notas) <= 500),
  obra_id          uuid references public.obras (id),
  equipo_id        uuid references public.equipos (id),
  desde            date not null,
  hasta            date not null,
  renglones        jsonb not null,               -- congelados, con el detalle de cada reporte
  combustible      jsonb not null,               -- informativo
  total            numeric(14,0) not null,
  creada_por       uuid not null references public.perfiles (id),
  creada_en        timestamptz not null default now(),
  anulada_en       timestamptz,
  motivo_anulacion text,
  check (hasta >= desde),
  check ((anulada_en is null) = (motivo_anulacion is null))
);
comment on table public.cuentas_cobro is
  'Cuentas de cobro (HU-36). Se escriben solo por crear_cuenta_cobro y anular_cuenta_cobro.';
alter table public.cuentas_cobro enable row level security;
revoke all on public.cuentas_cobro from anon;
revoke insert, update, delete on public.cuentas_cobro from authenticated;
create policy admin_lee on public.cuentas_cobro for select to authenticated using (public.es_admin());
create trigger t90_auditar after update or delete on public.cuentas_cobro
  for each row execute function public.auditar();

alter table public.reportes_diarios add column cuenta_id uuid references public.cuentas_cobro (id);
alter table public.viajes_material  add column cuenta_id uuid references public.cuentas_cobro (id);
comment on column public.reportes_diarios.cuenta_id is 'Cuenta de cobro en la que va; null = sin cobrar (HU-36)';
comment on column public.viajes_material.cuenta_id is 'Cuenta de cobro en la que va; null = sin cobrar (HU-36)';
create index rd_cuenta_idx on public.reportes_diarios (cuenta_id) where cuenta_id is not null;
create index viajes_cuenta_idx on public.viajes_material (cuenta_id) where cuenta_id is not null;

-- El celular no marca reportes como cobrados, y lo cobrado no cambia por debajo
-- de la cuenta. Recibo, observaciones, firma o "a revisar" sí se pueden tocar.
create function public.proteger_cobrado()
returns trigger language plpgsql set search_path = public as $$
declare
  v_fijos text[] := array['equipo_id', 'obra_id', 'fecha', 'lectura_inicial', 'lectura_final', 'cantera', 'punto_descargue'];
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
end $$;
create trigger t80_cobrado before insert or update on public.reportes_diarios
  for each row execute function public.proteger_cobrado();
create trigger t80_cobrado before insert or update on public.viajes_material
  for each row execute function public.proteger_cobrado();

-- Un recorrido escrito a mano: sin espacios de más y en mayúsculas.
create function public.lugar_normal(p text)
returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(upper(regexp_replace(trim(p), '\s+', ' ', 'g')), ''), 'SIN DATO')
$$;

-- Destino del viaje: donde descargó o, si no lo dijo, la obra.
create view public.viajes_por_cobrar with (security_invoker = true) as
  select v.id, v.equipo_id, v.obra_id, v.fecha, v.recibo, v.m3, v.estado, v.cuenta_id, v.capturado_en,
         lugar_normal(v.cantera) as origen,
         lugar_normal(coalesce(nullif(trim(v.punto_descargue), ''), o.nombre)) as destino,
         coalesce(m.nombre, v.material_otro) as material
    from viajes_material v
    left join obras o on o.id = v.obra_id
    left join materiales m on m.id = v.material_id;
revoke all on public.viajes_por_cobrar from anon, authenticated;

-- Combustible del periodo, para informar en la cuenta.
create function public.combustible_cuenta(p_desde date, p_hasta date, p_obra uuid, p_equipo uuid)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object(
           'tanqueos', count(*),
           'galones', coalesce(sum(t.galones), 0),
           'valor', round(coalesce(sum(coalesce(t.valor_cop, t.galones * t.precio_galon)), 0)),
           'pagado_hyn', round(coalesce(sum(coalesce(t.valor_cop, t.galones * t.precio_galon)) filter (where t.pagado_hyn), 0)),
           'sin_marcar', count(*) filter (where t.pagado_hyn is null))
    from tanqueos t
   where t.fecha between p_desde and p_hasta and t.estado <> 'anulado'
     and (p_obra is null or t.obra_id = p_obra)
     and (p_equipo is null or t.equipo_id = p_equipo)
$$;

create function public.cobro_pendiente(p_desde date, p_hasta date, p_obra uuid default null, p_equipo uuid default null)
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
                 count(*) filter (where d.estado = 'a_revisar') as a_revisar, array_agg(d.id) as ids
            from reportes_diarios d
            join equipos e on e.id = d.equipo_id
            left join tarifas_equipo tf on tf.equipo_id = e.id
           where d.fecha between p_desde and p_hasta and d.estado <> 'anulado' and d.cuenta_id is null
             and e.unidad = 'h' and d.trabajado >= 0
             and (p_obra is null or d.obra_id = p_obra) and (p_equipo is null or d.equipo_id = p_equipo)
           group by e.id
          union all
          select 'viajes', e.id, e.codigo, e.tipo, v.origen, v.destino,
                 count(*), max(tv.valor), count(*), 0,
                 count(*) filter (where v.estado = 'a_revisar'), array_agg(v.id)
            from viajes_por_cobrar v
            join equipos e on e.id = v.equipo_id
            left join tarifas_viaje tv on tv.origen = v.origen and tv.destino = v.destino
           where v.fecha between p_desde and p_hasta and v.estado <> 'anulado' and v.cuenta_id is null
             and (p_obra is null or v.obra_id = p_obra) and (p_equipo is null or v.equipo_id = p_equipo)
           group by e.id, v.origen, v.destino) r),
    -- Lo que no entra, para que nadie crea que ya se cobró todo.
    'ya_cobrados', (
      select count(*) from (
        select 1 from reportes_diarios d
         where d.fecha between p_desde and p_hasta and d.cuenta_id is not null
           and (p_obra is null or d.obra_id = p_obra) and (p_equipo is null or d.equipo_id = p_equipo)
        union all
        select 1 from viajes_material v
         where v.fecha between p_desde and p_hasta and v.cuenta_id is not null
           and (p_obra is null or v.obra_id = p_obra) and (p_equipo is null or v.equipo_id = p_equipo)) x),
    'sin_horas', (
      select count(*) from reportes_diarios d join equipos e on e.id = d.equipo_id
       where d.fecha between p_desde and p_hasta and d.estado <> 'anulado' and d.cuenta_id is null
         and e.unidad = 'h' and (d.trabajado is null or d.trabajado < 0)
         and (p_obra is null or d.obra_id = p_obra) and (p_equipo is null or d.equipo_id = p_equipo)),
    'combustible', combustible_cuenta(p_desde, p_hasta, p_obra, p_equipo),
    'siguiente', (select coalesce(max(numero), 0) + 1 from cuentas_cobro),
    'primera', not exists (select 1 from cuentas_cobro),
    'contratista', (select contratista from obras where id = p_obra));
end $$;
grant execute on function public.cobro_pendiente(date, date, uuid, uuid) to authenticated;

-- p: {id, cobrar_a, nit, notas, obra_id, equipo_id, desde, hasta, numero?,
--     renglones: [{tipo: horas|viajes, equipo_id, origen, destino, cantidad, valor_unitario, ids}
--                 | {tipo: otro, descripcion, cantidad, valor_unitario}]}
-- `numero` solo vale en la primera cuenta, para seguir el consecutivo del papel.
create function public.crear_cuenta_cobro(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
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
             jsonb_agg(jsonb_build_object('fecha', d.fecha, 'recibo', d.recibo, 'inicial', d.lectura_inicial,
                                          'final', d.lectura_final, 'cantidad', d.trabajado, 'standby', d.hubo_standby)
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
             jsonb_agg(jsonb_build_object('fecha', v.fecha, 'recibo', v.recibo, 'material', v.material,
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
end $$;
grant execute on function public.crear_cuenta_cobro(jsonb) to authenticated;

create function public.anular_cuenta_cobro(p_id uuid, p_motivo text)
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
  update reportes_diarios set cuenta_id = null where cuenta_id = p_id;
  update viajes_material set cuenta_id = null where cuenta_id = p_id;
  perform set_config('app.motivo', '', true);
end $$;
grant execute on function public.anular_cuenta_cobro(uuid, text) to authenticated;
