-- =============================================================================
-- HU-04 y HU-05 (S5): obras y equipos desde el panel
--
-- Hasta el S4 solo entraban por la semilla o el importador del maestro.
--   * guardar_equipo(jsonb): crea o edita un equipo, lo ubica en su obra
--     (ubicar_equipo) y guarda su valor hora, todo en una transacción.
--     Desactivar suelta su ubicación y su operador; no borra lo reportado.
--   * guardar_obra(jsonb): crea o edita una obra; cerrarla exige que no queden
--     máquinas ni personas en ella y cierra los permisos de tanqueo vigentes.
--   * Una obra cerrada no recibe máquinas, asignaciones ni permisos de tanqueo.
--   * Los cambios a obras quedan en auditoria, como los de equipos.
-- =============================================================================

-- Una obra cerrada no recibe nada nuevo --------------------------------------------
create function public.exigir_obra_activa()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from obras where id = new.obra_id and activa) then
    raise exception 'La obra está cerrada: no se le pueden agregar máquinas, personas ni permisos'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

-- "tz_" corre después de los demás before insert (t05 pone la obra de la máquina).
create trigger tz_obra_activa before insert on public.ubicaciones_equipo
  for each row execute function public.exigir_obra_activa();
create trigger tz_obra_activa before insert on public.asignaciones
  for each row execute function public.exigir_obra_activa();
create trigger tz_obra_activa before insert on public.permisos_tanqueo
  for each row execute function public.exigir_obra_activa();

create trigger t90_auditar after update or delete on public.obras
  for each row execute function public.auditar();

-- Equipos --------------------------------------------------------------------------
-- p: {id?, codigo, tipo, unidad?, marca, linea, placa, modelo_anio, motor, serie,
--     estado_manual, lectura_base, notas, activo, obra_id?, tarifa_hora?}
-- obra_id y tarifa_hora solo se tocan si vienen en p ("" o null borran la tarifa).
create function public.guardar_equipo(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v       equipos := jsonb_populate_record(null::equipos, p);
  v_id    uuid := v.id;
  v_antes equipos;
  v_obra  uuid;
  v_hoy   uuid;
  v_tarifa text;
  v_ahora timestamptz := clock_timestamp();  -- dos cambios en una transacción no chocan
begin
  if not es_admin() then raise exception 'Solo la administradora edita equipos' using errcode = '42501'; end if;
  v.codigo := upper(trim(v.codigo));
  if v.codigo is null or v.codigo !~ '^[A-Z]{2,4}-[0-9]{1,3}$' then
    raise exception 'El código va como EXC-01: de 2 a 4 letras, guion y número' using errcode = 'P0001';
  end if;
  if exists (select 1 from equipos where codigo = v.codigo and id is distinct from v_id) then
    raise exception 'Ya hay un equipo con el código %', v.codigo using errcode = 'P0001';
  end if;
  if nullif(trim(v.placa), '') is not null
     and exists (select 1 from equipos where upper(placa) = upper(trim(v.placa)) and id is distinct from v_id) then
    raise exception 'Ya hay un equipo con la placa %', upper(trim(v.placa)) using errcode = 'P0001';
  end if;
  if not exists (select 1 from tipos_equipo where codigo = v.tipo) then
    raise exception 'Escoja el tipo de equipo' using errcode = 'P0001';
  end if;
  v.unidad := coalesce(v.unidad, (select unidad from tipos_equipo where codigo = v.tipo));

  if v_id is null then
    insert into equipos (codigo, tipo, unidad, marca, linea, placa, modelo_anio, motor, serie,
                         estado_manual, lectura_base, notas, activo)
    values (v.codigo, v.tipo, v.unidad, nullif(trim(v.marca), ''), nullif(trim(v.linea), ''),
            nullif(upper(trim(v.placa)), ''), v.modelo_anio, nullif(trim(v.motor), ''), nullif(trim(v.serie), ''),
            coalesce(v.estado_manual, 'operativo'), v.lectura_base, nullif(trim(v.notas), ''), coalesce(v.activo, true))
    returning id into v_id;
  else
    select * into v_antes from equipos where id = v_id for update;
    if not found then raise exception 'El equipo ya no existe' using errcode = 'P0001'; end if;
    update equipos set
      codigo = v.codigo, tipo = v.tipo, unidad = v.unidad,
      marca = nullif(trim(v.marca), ''), linea = nullif(trim(v.linea), ''),
      placa = nullif(upper(trim(v.placa)), ''), modelo_anio = v.modelo_anio,
      motor = nullif(trim(v.motor), ''), serie = nullif(trim(v.serie), ''),
      estado_manual = coalesce(v.estado_manual, v_antes.estado_manual),
      lectura_base = v.lectura_base, notas = nullif(trim(v.notas), ''),
      activo = coalesce(v.activo, v_antes.activo)
    where id = v_id;
  end if;

  select obra_id into v_hoy from ubicaciones_equipo where equipo_id = v_id and vigencia @> v_ahora;

  -- Desactivar: la máquina sale de su obra y su operador queda libre.
  if coalesce(v.activo, true) = false then
    update asignaciones set hasta = v_ahora where equipo_id = v_id and vigencia @> v_ahora;
    update ubicaciones_equipo set hasta = v_ahora where equipo_id = v_id and vigencia @> v_ahora;
  elsif p ? 'obra_id' then
    v_obra := nullif(p ->> 'obra_id', '')::uuid;
    if v_obra is null and v_hoy is not null then
      raise exception 'Una máquina ubicada no queda sin obra: escoja la obra a la que se mueve' using errcode = 'P0001';
    end if;
    if v_obra is not null and v_obra is distinct from v_hoy then
      perform ubicar_equipo(v_id, v_obra, v_ahora);
    end if;
  end if;

  if p ? 'tarifa_hora' then
    v_tarifa := nullif(trim(p ->> 'tarifa_hora'), '');
    if v_tarifa is null then
      delete from tarifas_equipo where equipo_id = v_id;
    else
      insert into tarifas_equipo (equipo_id, tarifa_hora) values (v_id, v_tarifa::numeric)
      on conflict (equipo_id) do update set tarifa_hora = excluded.tarifa_hora;
    end if;
  end if;
  return v_id;
end $$;

-- Obras ----------------------------------------------------------------------------
-- p: {id?, nombre, direccion, contratista, responsable, inicio, cierre, activa}
create function public.guardar_obra(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v       obras := jsonb_populate_record(null::obras, p);
  v_id    uuid := v.id;
  v_antes obras;
  v_maq   text;
  v_gente text;
begin
  if not es_admin() then raise exception 'Solo la administradora edita obras' using errcode = '42501'; end if;
  v.nombre := trim(v.nombre);
  if coalesce(v.nombre, '') = '' then raise exception 'Escriba el nombre de la obra' using errcode = 'P0001'; end if;
  if exists (select 1 from obras where lower(nombre) = lower(v.nombre) and id is distinct from v_id) then
    raise exception 'Ya hay una obra llamada %', v.nombre using errcode = 'P0001';
  end if;

  if v_id is null then
    insert into obras (nombre, direccion, contratista, responsable, inicio, activa)
    values (v.nombre, nullif(trim(v.direccion), ''), nullif(trim(v.contratista), ''),
            nullif(trim(v.responsable), ''), v.inicio, true)
    returning id into v_id;
    return v_id;
  end if;

  select * into v_antes from obras where id = v_id for update;
  if not found then raise exception 'La obra ya no existe' using errcode = 'P0001'; end if;

  if v_antes.activa and v.activa = false then
    select string_agg(e.codigo, ', ' order by e.codigo) into v_maq
      from ubicaciones_equipo u join equipos e on e.id = u.equipo_id
     where u.obra_id = v_id and u.vigencia @> now();
    if v_maq is not null then
      raise exception 'Antes de cerrar la obra, mueva sus máquinas a otra obra: %', v_maq using errcode = 'P0001';
    end if;
    select string_agg(pf.nombre, ', ' order by pf.nombre) into v_gente
      from asignaciones a join perfiles pf on pf.id = a.perfil_id
     where a.obra_id = v_id and a.vigencia @> now();
    if v_gente is not null then
      raise exception 'Antes de cerrar la obra, asigne a otra obra a: %', v_gente using errcode = 'P0001';
    end if;
    update permisos_tanqueo set hasta = now() where obra_id = v_id and vigencia @> now();
    delete from permisos_tanqueo where obra_id = v_id and desde > now();
  end if;

  v.activa := coalesce(v.activa, v_antes.activa);
  update obras set
    nombre = v.nombre, direccion = nullif(trim(v.direccion), ''),
    contratista = nullif(trim(v.contratista), ''), responsable = nullif(trim(v.responsable), ''),
    inicio = v.inicio, activa = v.activa,
    -- abierta: sin cierre; cerrada: la fecha que escribió, la que tenía o hoy
    cierre = case when v.activa then null else coalesce(v.cierre, v_antes.cierre, fecha_local(now())) end
  where id = v_id;
  return v_id;
end $$;

grant execute on function public.guardar_equipo(jsonb), public.guardar_obra(jsonb) to authenticated;
