-- =============================================================================
-- HU-33 (S7): ítems para una máquina específica
--
-- Un ítem se podía limitar a tipos de máquina; ahora también a máquinas
-- concretas (EXC-02). Sale en una máquina si su tipo está marcado o si ella
-- está en la lista. Sin tipos ni máquinas, sale en todas, como antes.
-- =============================================================================

alter table public.campos_formulario add column equipos uuid[] not null default '{}';
comment on column public.campos_formulario.equipos is
  'Máquinas concretas en las que sale, además de las de tipos_equipo; las dos vacías = todas (HU-33)';

-- Igual que en 20261222130000, más las máquinas.
create or replace function public.guardar_campo_formulario(p jsonb)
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
    -- Un panel que aún no conoce las máquinas no las borra.
    if not p ? 'equipos' then v.equipos := v_antes.equipos; end if;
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
  v.equipos := coalesce(v.equipos, '{}');
  if exists (select 1 from unnest(v.equipos) e where e is null or e not in (select id from equipos)) then
    raise exception 'Hay una máquina que no existe' using errcode = 'P0001';
  end if;

  if v.id is null then
    insert into campos_formulario (formulario, etiqueta, tipo, opciones, obligatorio, llena, tipos_equipo, equipos, orden)
    values (v.formulario, v.etiqueta, v.tipo, v.opciones, coalesce(v.obligatorio, false),
            coalesce(v.llena, 'celular'), v.tipos_equipo, v.equipos,
            (select coalesce(max(orden), 0) + 1 from campos_formulario where formulario = v.formulario))
    returning id into v.id;
  else
    update campos_formulario
       set etiqueta = v.etiqueta, opciones = v.opciones, obligatorio = coalesce(v.obligatorio, false),
           llena = coalesce(v.llena, 'celular'), tipos_equipo = v.tipos_equipo, equipos = v.equipos, activo = v.activo,
           actualizado_en = now()
     where id = v.id;
  end if;
  return v.id;
end $$;

-- Igual que en 20261222130000, más las máquinas de cada ítem.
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
    -- HU-33: ítems propios de H&N que llena el celular. En el control diario y
    -- el viaje ya vienen los de su máquina; en el tanqueo la app escoge según la
    -- máquina que se tanquea.
    'campos_formulario', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', c.id, 'formulario', c.formulario, 'etiqueta', c.etiqueta, 'tipo', c.tipo,
                 'opciones', c.opciones, 'obligatorio', c.obligatorio, 'tipos_equipo', c.tipos_equipo, 'equipos', c.equipos)
                 order by c.formulario, c.orden, c.creado_en), '[]')
        from campos_formulario c
        where c.activo and c.llena = 'celular'
          and (c.formulario = 'tanqueo'
            or (cardinality(c.tipos_equipo) = 0 and cardinality(c.equipos) = 0)
            or v_asig.equipo_id = any (c.equipos)
            or (select e.tipo from equipos e where e.id = v_asig.equipo_id) = any (c.tipos_equipo))
          and ((c.formulario = 'control_diario' and v_perfil.rol = 'operador')
            or (c.formulario = 'viaje' and v_perfil.rol = 'volquetero')
            or (c.formulario = 'tanqueo' and v_tanquea))),
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;
