-- =============================================================================
-- HU-33 (S7): ítems que la administradora agrega a los formularios
--
--   * campos_formulario: los ítems propios del control diario, el tanqueo y el
--     viaje. Los datos base y el preoperacional no se tocan por aquí.
--   * datos_extra (reportes_diarios, tanqueos, viajes_material): las respuestas,
--     {"<id del ítem>": valor}. Cambiar el nombre de un ítem no toca lo respondido.
--   * Quitar un ítem es desactivarlo: sale del formulario y lo respondido queda.
--   * Un reporte sin un ítem obligatorio se guarda igual y no queda a revisar
--     por eso (regla 3): el panel lo muestra "sin responder".
-- =============================================================================

create table public.campos_formulario (
  id             uuid primary key default gen_random_uuid(),
  formulario     text not null check (formulario in ('control_diario', 'tanqueo', 'viaje')),
  etiqueta       text not null check (char_length(trim(etiqueta)) between 1 and 60),
  tipo           text not null check (tipo in ('si_no', 'lista', 'numero', 'texto')),
  opciones       text[] not null default '{}',
  obligatorio    boolean not null default false,
  llena          text not null default 'celular' check (llena in ('celular', 'panel')),
  tipos_equipo   text[] not null default '{}',   -- códigos de tipos_equipo; vacío = todas
  orden          integer not null default 0,
  activo         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  check (tipo <> 'lista' or cardinality(opciones) >= 2)
);
comment on table public.campos_formulario is 'Ítems configurables de los formularios de campo (HU-33)';
-- Dos ítems vigentes con el mismo nombre en un formulario no se distinguirían.
create unique index campos_formulario_etiqueta_uk
  on public.campos_formulario (formulario, lower(trim(etiqueta))) where activo;

alter table public.campos_formulario enable row level security;
revoke all on public.campos_formulario from anon;
create policy leer_activos on public.campos_formulario for select to authenticated
  using (public.mi_rol() is not null);
create policy admin_escribe on public.campos_formulario for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
create trigger t90_auditar after update or delete on public.campos_formulario
  for each row execute function public.auditar();

-- Respuestas ------------------------------------------------------------------------
alter table public.reportes_diarios add column datos_extra jsonb not null default '{}';
alter table public.tanqueos         add column datos_extra jsonb not null default '{}';
alter table public.viajes_material  add column datos_extra jsonb not null default '{}';
comment on column public.reportes_diarios.datos_extra is 'Respuestas a campos_formulario: {id del ítem: valor} (HU-33)';
comment on column public.tanqueos.datos_extra is 'Respuestas a campos_formulario: {id del ítem: valor} (HU-33)';
comment on column public.viajes_material.datos_extra is 'Respuestas a campos_formulario: {id del ítem: valor} (HU-33)';

-- Algo mal formado en los ítems no puede tumbar el reporte entero.
create function public.normalizar_datos_extra()
returns trigger language plpgsql set search_path = public as $$
begin
  if jsonb_typeof(new.datos_extra) is distinct from 'object' then
    new.datos_extra := '{}';
  end if;
  return new;
end $$;
create trigger t05_datos_extra before insert on public.reportes_diarios
  for each row execute function public.normalizar_datos_extra();
create trigger t05_datos_extra before insert on public.tanqueos
  for each row execute function public.normalizar_datos_extra();
create trigger t05_datos_extra before insert on public.viajes_material
  for each row execute function public.normalizar_datos_extra();

-- Crear o editar un ítem -------------------------------------------------------------
-- p: {id?, formulario, etiqueta, tipo, opciones, obligatorio, llena, tipos_equipo, activo}
-- El formulario y el tipo no cambian después de creado: lo ya respondido
-- dejaría de tener sentido. Para eso se quita el ítem y se crea otro.
create function public.guardar_campo_formulario(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v       campos_formulario := jsonb_populate_record(null::campos_formulario, p);
  v_antes campos_formulario;
begin
  if not es_admin() then
    raise exception 'Solo la administradora cambia los formularios' using errcode = '42501';
  end if;
  if v.id is not null then
    select * into v_antes from campos_formulario where id = v.id for update;
    if not found then raise exception 'El ítem ya no existe' using errcode = 'P0001'; end if;
    v.formulario := v_antes.formulario;
    v.tipo := v_antes.tipo;
  end if;

  v.etiqueta := trim(v.etiqueta);
  if coalesce(v.etiqueta, '') = '' then
    raise exception 'Escriba el nombre del ítem' using errcode = 'P0001';
  end if;
  if char_length(v.etiqueta) > 60 then
    raise exception 'El nombre es muy largo (máximo 60 letras)' using errcode = 'P0001';
  end if;
  v.activo := coalesce(v.activo, true);
  if v.activo and exists (
    select 1 from campos_formulario
     where formulario = v.formulario and activo and lower(trim(etiqueta)) = lower(v.etiqueta)
       and id is distinct from v.id) then
    raise exception 'Ya hay un ítem llamado %', v.etiqueta using errcode = 'P0001';
  end if;

  if v.tipo = 'lista' then
    -- Sin vacías ni repetidas, en el orden en que las escribió.
    select coalesce(array_agg(o order by n), '{}') into v.opciones
      from (select trim(x) o, min(n) n from unnest(v.opciones) with ordinality u(x, n)
             where trim(x) <> '' group by trim(x)) s;
    if cardinality(v.opciones) < 2 then
      raise exception 'Escriba al menos dos opciones para la lista' using errcode = 'P0001';
    end if;
  else
    v.opciones := '{}';
  end if;
  v.tipos_equipo := coalesce(v.tipos_equipo, '{}');
  if exists (select 1 from unnest(v.tipos_equipo) t where t not in (select codigo from tipos_equipo)) then
    raise exception 'Hay un tipo de máquina que no existe' using errcode = 'P0001';
  end if;

  if v.id is null then
    insert into campos_formulario (formulario, etiqueta, tipo, opciones, obligatorio, llena, tipos_equipo, orden)
    values (v.formulario, v.etiqueta, v.tipo, v.opciones, coalesce(v.obligatorio, false),
            coalesce(v.llena, 'celular'), v.tipos_equipo,
            (select coalesce(max(orden), 0) + 1 from campos_formulario where formulario = v.formulario))
    returning id into v.id;
  else
    update campos_formulario
       set etiqueta = v.etiqueta, opciones = v.opciones, obligatorio = coalesce(v.obligatorio, false),
           llena = coalesce(v.llena, 'celular'), tipos_equipo = v.tipos_equipo, activo = v.activo,
           actualizado_en = now()
     where id = v.id;
  end if;
  return v.id;
end $$;
grant execute on function public.guardar_campo_formulario(jsonb) to authenticated;

-- El orden en que salen: la lista de ids, de arriba a abajo.
create function public.ordenar_campos_formulario(p_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if not es_admin() then
    raise exception 'Solo la administradora cambia los formularios' using errcode = '42501';
  end if;
  update campos_formulario c
     set orden = u.n, actualizado_en = now()
    from unnest(p_ids) with ordinality u(id, n)
   where c.id = u.id and c.orden is distinct from u.n;
end $$;
grant execute on function public.ordenar_campos_formulario(uuid[]) to authenticated;

-- El celular baja sus ítems con lo demás, para tenerlos sin señal ------------------------
create or replace function public.datos_campo()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_perfil  perfiles;
  v_asig    asignaciones;
  v_fam     familia_formato;
  v_obras   uuid[];
  v_equipos uuid[];
  v_tanquea boolean;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario inactivo o sin perfil' using errcode = '42501'; end if;
  select * into v_asig from asignaciones where perfil_id = v_perfil.id and vigencia @> now();
  select te.familia into v_fam from equipos e join tipos_equipo te on te.codigo = e.tipo where e.id = v_asig.equipo_id;
  v_equipos := equipos_de_tanqueo(v_perfil.id, now());
  v_obras := obras_de_tanqueo(v_perfil.id, now());
  v_tanquea := v_perfil.rol = 'combustible' or exists (
    select 1 from equipos where id = any (v_equipos) and activo);

  return jsonb_build_object(
    'generado_en', now(),
    'perfil', to_jsonb(v_perfil) - 'creado_en' - 'actualizado_en',
    'asignacion', case when v_asig.id is null then null else jsonb_build_object(
        'id', v_asig.id, 'desde', v_asig.desde,
        'obra', (select jsonb_build_object('id', o.id, 'nombre', o.nombre) from obras o where o.id = v_asig.obra_id),
        'equipo', (select to_jsonb(e) - 'creado_en' - 'actualizado_en' || jsonb_build_object('familia', v_fam)
                     from equipos e where e.id = v_asig.equipo_id)) end,
    'tanquea', v_tanquea,
    -- Máquinas de sus permisos (al encargado le salen primero, junto a las de su obra).
    'equipos_tanqueo', case when v_tanquea then to_jsonb(v_equipos) end,
    -- Encargado: su obra. Con permiso: las obras donde están hoy sus máquinas.
    'obras_tanqueo', case when v_tanquea then (
        select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'nombre', o.nombre) order by o.nombre), '[]')
        from obras o
        where o.id = any (v_obras)
           or (v_perfil.rol <> 'combustible' and o.id in (
                 select u.obra_id from ubicaciones_equipo u
                  where u.equipo_id = any (v_equipos) and u.vigencia @> now()))) end,
    -- Para tanquear: equipos activos con su operador vigente (para "Entregado a").
    -- Encargado: todos; con permiso: solo sus máquinas autorizadas.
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
        where e.activo and (v_perfil.rol = 'combustible' or e.id = any (v_equipos))) end,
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
    -- Encargado: los de su obra y los de máquinas sin obra fija. Todos: los de sus máquinas autorizadas.
    'solicitudes_pendientes', case when v_tanquea then (
        select coalesce(jsonb_agg(to_jsonb(s) order by s.capturado_en), '[]')
        from solicitudes_combustible s
        where s.estado = 'pendiente'
          and (s.equipo_id = any (v_equipos)
               or (v_perfil.rol = 'combustible'
                   and (s.obra_id is null or s.obra_id = any (v_obras) or s.obra_id = v_asig.obra_id)))) end,
    -- HU-33: ítems propios de H&N que llena el celular. La app muestra los que
    -- aplican al tipo de máquina (vacío = todas).
    'campos_formulario', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', c.id, 'formulario', c.formulario, 'etiqueta', c.etiqueta, 'tipo', c.tipo,
                 'opciones', c.opciones, 'obligatorio', c.obligatorio, 'tipos_equipo', c.tipos_equipo)
                 order by c.formulario, c.orden, c.creado_en), '[]')
        from campos_formulario c
        where c.activo and c.llena = 'celular'
          and ((c.formulario = 'control_diario' and v_perfil.rol = 'operador')
            or (c.formulario = 'viaje' and v_perfil.rol = 'volquetero')
            or (c.formulario = 'tanqueo' and v_tanquea))),
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;

-- Corrección auditada, ahora también de los ítems ----------------------------------------
create or replace function public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'novedades', 'novedad_otro',
                                       'actividad_id', 'actividad_otra', 'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id', 'datos_extra']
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
end $$;
