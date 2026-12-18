-- =============================================================================
-- Equipos sin obra fija y conductores de vehículos (18-dic-2026, PO)
--
-- Una camioneta o un motocarro anda por muchas obras: no tiene obra fija.
--   * "Sin obra fija" = la máquina no tiene ubicación vigente. guardar_equipo y
--     ubicar_equipo aceptan obra vacía: cierran la ubicación y la asignación de
--     su conductor sigue, sin obra.
--   * asignaciones.obra_id deja de ser obligatoria cuando hay máquina (el
--     encargado de combustible, sin máquina, sigue necesitando obra).
--   * Sus reportes se guardan sin obra y NO llegan a revisar (regla 2: la obra
--     es la de la máquina). El tanqueo toma la obra del encargado (t15 ya lo
--     hace). Sus pedidos de combustible los ve cualquier encargado.
--   * Camionetas, volquetas, camiones y motocarros no hacen control diario:
--     los maneja un conductor (rol 'volquetero', que en pantalla se llama
--     Conductor): preoperacional y viajes (MTO-FTO-009). Las máquinas de
--     trabajo (excavadoras, retros, minicargadores, compactadores) las maneja
--     un operador. cambiar_operador no cruza los dos.
-- =============================================================================

alter table public.asignaciones alter column obra_id drop not null;
alter table public.asignaciones
  add constraint asignaciones_con_obra_o_equipo check (equipo_id is not null or obra_id is not null);
comment on column public.asignaciones.obra_id is
  'Obra de la máquina (t05) o del encargado de combustible. Vacía: máquina sin obra fija';

-- Vehículo (lo maneja un conductor) o máquina de trabajo (un operador).
create function public.es_vehiculo(p_equipo uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select te.familia in ('VC', 'VL') from equipos e join tipos_equipo te on te.codigo = e.tipo where e.id = p_equipo
$$;
revoke execute on function public.es_vehiculo(uuid) from public, anon;

-- t05: si la máquina no está ubicada y no se mandó obra, queda sin obra fija.
create or replace function public.obra_de_la_asignacion()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_obra uuid;
begin
  if new.equipo_id is null then
    return new;
  end if;
  v_obra := obra_del_equipo(new.equipo_id, new.desde);
  if v_obra is not null then
    new.obra_id := v_obra;
  elsif new.obra_id is not null then
    insert into ubicaciones_equipo (equipo_id, obra_id, desde) values (new.equipo_id, new.obra_id, new.desde);
  end if;
  return new;
end $$;

-- Sin obra no hay obra cerrada que revisar.
create or replace function public.exigir_obra_activa()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.obra_id is not null and not exists (select 1 from obras where id = new.obra_id and activa) then
    raise exception 'La obra está cerrada: no se le pueden agregar máquinas, personas ni permisos'
      using errcode = 'P0001';
  end if;
  return new;
end $$;

-- Mueve una máquina a otra obra desde [p_desde], o la deja sin obra fija (p_obra
-- nulo). Su operador sigue con ella. Devuelve la ubicación nueva (nula sin obra).
create or replace function public.ubicar_equipo(p_equipo uuid, p_obra uuid, p_desde timestamptz default now())
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id   uuid;
  v_asig asignaciones;
begin
  if not es_admin() then
    raise exception 'Solo la administradora ubica máquinas' using errcode = '42501';
  end if;
  if exists (select 1 from ubicaciones_equipo where equipo_id = p_equipo and desde >= p_desde) then
    raise exception 'La máquina ya tiene una ubicación desde esa fecha o después';
  end if;
  update ubicaciones_equipo set hasta = p_desde
   where equipo_id = p_equipo and vigencia @> p_desde;
  if p_obra is not null then
    insert into ubicaciones_equipo (equipo_id, obra_id, desde) values (p_equipo, p_obra, p_desde)
    returning id into v_id;
  end if;

  -- La asignación vigente de la máquina se parte: hasta p_desde en la obra
  -- vieja, desde p_desde en la nueva (o sin obra).
  select * into v_asig from asignaciones where equipo_id = p_equipo and vigencia @> p_desde;
  if found and v_asig.obra_id is distinct from p_obra then
    if v_asig.desde = p_desde then
      update asignaciones set obra_id = p_obra where id = v_asig.id;
    else
      update asignaciones set hasta = p_desde where id = v_asig.id;
      insert into asignaciones (perfil_id, equipo_id, obra_id, desde, hasta)
      values (v_asig.perfil_id, p_equipo, p_obra, p_desde, v_asig.hasta);
    end if;
  end if;
  return v_id;
end $$;

-- guardar_equipo: obra_id vacío = sin obra fija (antes: error si estaba ubicada).
create or replace function public.guardar_equipo(p jsonb)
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
    if v_obra is distinct from v_hoy then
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

-- cambiar_operador: ya no exige obra; vehículos con conductor, máquinas con operador.
create or replace function public.cambiar_operador(p_equipo uuid, p_perfil uuid, p_desde timestamptz default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_desde  timestamptz := coalesce(p_desde, clock_timestamp());
  v_equipo equipos;
  v_perfil perfiles;
  v_actual asignaciones;
begin
  if not es_admin() then
    raise exception 'Solo la administradora asigna operadores' using errcode = '42501';
  end if;
  select * into v_equipo from equipos where id = p_equipo;
  if not found or not v_equipo.activo then
    raise exception 'La máquina no existe o está desactivada' using errcode = 'P0001';
  end if;
  if v_desde > clock_timestamp() + interval '1 minute' then
    raise exception 'La fecha no puede ser futura' using errcode = 'P0001';
  end if;
  if exists (select 1 from asignaciones where equipo_id = p_equipo and desde >= v_desde) then
    raise exception 'La máquina ya tiene un cambio de operador en esa fecha o después' using errcode = 'P0001';
  end if;
  select * into v_actual from asignaciones where equipo_id = p_equipo and vigencia @> v_desde;

  -- Sin operador
  if p_perfil is null then
    if v_actual.id is not null then
      update asignaciones set hasta = v_desde where id = v_actual.id;
    end if;
    return null;
  end if;

  select * into v_perfil from perfiles where id = p_perfil;
  if not found or not v_perfil.activo then
    raise exception 'Esa persona no existe o está desactivada' using errcode = 'P0001';
  end if;
  if v_perfil.rol not in ('operador', 'volquetero') then
    raise exception '% no maneja máquinas (su rol es %)', v_perfil.nombre, v_perfil.rol using errcode = 'P0001';
  end if;
  if coalesce(es_vehiculo(p_equipo), false) and v_perfil.rol = 'operador' then
    raise exception '% es operador: los vehículos los maneja un conductor (no hace control diario)', v_perfil.nombre
      using errcode = 'P0001';
  end if;
  if not coalesce(es_vehiculo(p_equipo), false) and v_perfil.rol = 'volquetero' then
    raise exception '% es conductor: las máquinas de trabajo las maneja un operador', v_perfil.nombre
      using errcode = 'P0001';
  end if;
  if v_actual.perfil_id = p_perfil then
    return v_actual.id;  -- ya la maneja
  end if;
  if exists (select 1 from asignaciones where perfil_id = p_perfil and desde >= v_desde) then
    raise exception '% ya tiene otra asignación en esa fecha o después', v_perfil.nombre using errcode = 'P0001';
  end if;
  return asignar(p_perfil, null, p_equipo, v_desde);
end $$;

-- Pedidos de combustible de una máquina sin obra: los ve cualquier encargado.
drop policy ver_solicitud on public.solicitudes_combustible;
create policy ver_solicitud on public.solicitudes_combustible for select to authenticated
  using (solicitante_id = auth.uid() or public.es_admin()
         or (public.mi_rol() = 'combustible' and (obra_id is null or obra_id = (
               select a.obra_id from public.asignaciones a
                where a.perfil_id = auth.uid() and a.vigencia @> now()))));

-- datos_campo: los pedidos pendientes de máquinas sin obra fija le llegan a quien
-- tanquea (el encargado ya baja todos los equipos).
create or replace function public.datos_campo()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_perfil perfiles;
  v_asig   asignaciones;
  v_fam    familia_formato;
  v_obras  uuid[];
  v_tanquea boolean;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario inactivo o sin perfil' using errcode = '42501'; end if;
  select * into v_asig from asignaciones where perfil_id = v_perfil.id and vigencia @> now();
  select te.familia into v_fam from equipos e join tipos_equipo te on te.codigo = e.tipo where e.id = v_asig.equipo_id;
  v_obras := obras_de_tanqueo(v_perfil.id, now());
  v_tanquea := v_perfil.rol = 'combustible' or cardinality(v_obras) > 0;

  return jsonb_build_object(
    'generado_en', now(),
    'perfil', to_jsonb(v_perfil) - 'creado_en' - 'actualizado_en',
    'asignacion', case when v_asig.id is null then null else jsonb_build_object(
        'id', v_asig.id, 'desde', v_asig.desde,
        'obra', (select jsonb_build_object('id', o.id, 'nombre', o.nombre) from obras o where o.id = v_asig.obra_id),
        'equipo', (select to_jsonb(e) - 'creado_en' - 'actualizado_en' || jsonb_build_object('familia', v_fam)
                     from equipos e where e.id = v_asig.equipo_id)) end,
    -- HU-31: obras donde puede tanquear hoy (encargado: la suya + permisos)
    'obras_tanqueo', case when v_tanquea then (
        select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'nombre', o.nombre) order by o.nombre), '[]')
        from obras o where o.id = any (v_obras)) end,
    -- Para tanquear: equipos activos con su operador vigente (para "Entregado a").
    -- Encargado: todos; con permiso: solo los de sus obras.
    'equipos', case when v_tanquea then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', e.id, 'codigo', e.codigo, 'tipo', e.tipo, 'clase', te.clase, 'placa', e.placa,
                 'unidad', e.unidad, 'ultima_lectura', e.ultima_lectura,
                 'operador_id', a.perfil_id, 'operador_nombre', pf.nombre,
                 'obra_id', u.obra_id) order by e.codigo), '[]')
        from equipos e
        join tipos_equipo te on te.codigo = e.tipo
        left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
        left join ubicaciones_equipo u on u.equipo_id = e.id and u.vigencia @> now()
        left join perfiles pf on pf.id = a.perfil_id
        where e.activo and (v_perfil.rol = 'combustible' or u.obra_id = any (v_obras))) end,
    'plantilla', case when v_fam is null or v_perfil.rol not in ('operador', 'volquetero') then null else (
        select jsonb_build_object('id', pl.id, 'familia', pl.familia, 'version', pl.version,
                 'codigo_formato', pl.codigo_formato, 'titulo', pl.titulo,
                 'items', (select jsonb_agg(to_jsonb(i) - 'plantilla_id' order by i.numero)
                             from items_aplicables(pl.id, v_asig.equipo_id) i))
        from plantillas_inspeccion pl where pl.familia = v_fam and pl.activa) end,
    'materiales', case when v_perfil.rol = 'volquetero' then (
        select jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by nombre)
        from materiales where activo) end,
    -- Conductor: canteras conocidas (sugerencias; puede escribir otra)
    'canteras', case when v_perfil.rol = 'volquetero' then (
        select coalesce(jsonb_agg(nombre order by orden, nombre), '[]')
        from canteras where activo) end,
    -- Operador: actividades del control diario (MTO-PRC-003)
    'actividades', case when v_perfil.rol = 'operador' then (
        select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by orden, nombre), '[]')
        from actividades where activo) end,
    'solicitudes_pendientes', case when v_tanquea then (
        select coalesce(jsonb_agg(to_jsonb(s) order by s.capturado_en), '[]')
        from solicitudes_combustible s
        where s.estado = 'pendiente'
          and (s.obra_id is null or s.obra_id = any (v_obras)
               or (v_perfil.rol = 'combustible' and s.obra_id = v_asig.obra_id))) end,
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;

-- R1 · Flota por obra: las máquinas sin obra fija salen en su propio renglón, al final.
create or replace function public.resumen_r1_flota_por_obra(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, apto bigint, restringido bigint, no_apto bigint, varado_mant bigint, total bigint, maquinas jsonb)
language sql stable set search_path = public as $$
  select coalesce(o.nombre, 'Sin obra fija'),
         count(*) filter (where e.estado = 'operativo'),
         count(*) filter (where e.estado = 'restringido'),
         count(*) filter (where e.estado = 'no_apto'),
         count(*) filter (where e.estado in ('varado', 'mantenimiento', 'fuera_servicio')),
         count(*),
         jsonb_agg(jsonb_build_object(
             'codigo', e.codigo,
             'tipo', te.nombre,
             'estado', case e.estado when 'operativo' then 'Apto' when 'restringido' then 'Restringido'
                                     when 'no_apto' then 'No apto' when 'varado' then 'Varado'
                                     when 'mantenimiento' then 'En taller' else 'Fuera de servicio' end,
             'operador', pf.nombre)
           order by case e.estado when 'no_apto' then 1 when 'restringido' then 2 when 'varado' then 3
                                  when 'mantenimiento' then 4 when 'fuera_servicio' then 5 else 6 end, e.codigo)
    from equipos e
    join tipos_equipo te on te.codigo = e.tipo
    left join ubicaciones_equipo u on u.equipo_id = e.id and u.vigencia @> now()
    left join obras o on o.id = u.obra_id
    left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
    left join perfiles pf on pf.id = a.perfil_id
   where e.activo and (o.activa or (o.id is null and te.clase = 'mayor'))  -- los menores salen del almacén
   group by o.nombre
   order by o.nombre is null, count(*) filter (where e.estado = 'no_apto') desc, o.nombre
$$;
