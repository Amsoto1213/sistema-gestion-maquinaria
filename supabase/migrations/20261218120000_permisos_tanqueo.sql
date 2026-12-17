-- =============================================================================
-- HU-31 · Permiso para tanquear por obra
--
-- La administradora autoriza a una persona (operador, conductor o un encargado
-- que atiende varias obras) a tanquear en las obras que ella elija, desde una
-- fecha y hasta otra. Decidido por Amilcar el 16-dic-2026.
--
--   * Puede guardar tanqueos el encargado de combustible o quien tenga o haya
--     tenido un permiso. Si el permiso no estaba vigente a la hora de captura,
--     el tanqueo se guarda igual y llega a revisar (regla 3: nunca rechazar).
--   * Las obras de una persona para tanquear = la obra de su asignación, si es
--     encargado de combustible, más las de sus permisos vigentes.
--   * Un tanqueo de una máquina fuera de esas obras llega a revisar.
--   * Si despacha y recibe la misma persona (se tanquea su propia máquina),
--     llega a revisar: nadie más da fe de los galones.
--   * La obra del tanqueo sigue siendo la de la máquina (t15).
-- =============================================================================

create table public.permisos_tanqueo (
  id         uuid primary key default gen_random_uuid(),
  perfil_id  uuid not null references public.perfiles (id),
  obra_id    uuid not null references public.obras (id),
  desde      timestamptz not null default now(),
  hasta      timestamptz,
  vigencia   tstzrange generated always as (tstzrange(desde, hasta, '[)')) stored,
  creado_por uuid references public.perfiles (id) default auth.uid(),
  creado_en  timestamptz not null default now(),
  check (hasta is null or hasta > desde),
  constraint permisos_tanqueo_sin_traslape
    exclude using gist (perfil_id with =, obra_id with =, vigencia with &&)
);
create index permisos_tanqueo_perfil_idx on public.permisos_tanqueo (perfil_id);

comment on table public.permisos_tanqueo is
  'HU-31: obras donde una persona puede tanquear, con vigencia. Solo la administradora los da o los cierra';

alter table public.permisos_tanqueo enable row level security;
create policy ver_propio_o_admin on public.permisos_tanqueo for select to authenticated
  using (perfil_id = auth.uid() or public.es_admin());
create policy admin_escribe on public.permisos_tanqueo for all to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Obras donde [p_perfil] puede tanquear en [p_ts].
create function public.obras_de_tanqueo(p_perfil uuid, p_ts timestamptz default now())
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct obra_id), '{}') from (
    select a.obra_id from asignaciones a join perfiles p on p.id = a.perfil_id
     where a.perfil_id = p_perfil and p.rol = 'combustible' and a.vigencia @> p_ts
    union all
    select pt.obra_id from permisos_tanqueo pt
     where pt.perfil_id = p_perfil and pt.vigencia @> p_ts
  ) o
$$;

-- Quién puede guardar un tanqueo: el encargado, o quien alguna vez tuvo permiso
-- (si ya venció, el tanqueo hecho sin señal no se pierde: llega a revisar).
create function public.puede_guardar_tanqueos()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(mi_rol() = 'combustible', false)
      or (mi_rol() is not null and exists (select 1 from permisos_tanqueo where perfil_id = auth.uid()))
$$;

drop policy encargado_inserta on public.tanqueos;
create policy encargado_o_permiso_inserta on public.tanqueos for insert to authenticated
  with check (despachado_por = auth.uid() and public.puede_guardar_tanqueos());

-- Reglas del tanqueo (después de t10 y t15: ya tiene persona y obra de la máquina).
create or replace function public.reglas_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.lectura is null and exists (
       select 1 from equipos e join tipos_equipo te on te.codigo = e.tipo
        where e.id = new.equipo_id and te.clase = 'mayor') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'equipo mayor sin horómetro o km');
  end if;

  -- Con sesión de servicio (importaciones, pruebas) no se juzga el permiso.
  if auth.uid() is not null and new.obra_id is not null
     and not (new.obra_id = any (obras_de_tanqueo(new.despachado_por, new.capturado_en))) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'tanqueo fuera de sus obras autorizadas');
  end if;

  if new.entregado_a_id is not null and new.entregado_a_id = new.despachado_por then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'despachó y recibió la misma persona');
  end if;
  return new;
end $$;

-- datos_campo: el operador o conductor con permiso baja las obras donde puede
-- tanquear, sus equipos y los pedidos pendientes de esas obras. El encargado
-- sigue bajando todos los equipos (los de otras obras salen al buscar).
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
          and (s.obra_id = any (v_obras) or (v_perfil.rol = 'combustible' and s.obra_id = v_asig.obra_id))) end,
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;

-- Funciones nuevas: nadie las ejecuta por la API (las usan RLS, triggers y datos_campo).
revoke execute on function public.obras_de_tanqueo(uuid, timestamptz), public.puede_guardar_tanqueos() from public, anon;
grant execute on function public.puede_guardar_tanqueos() to authenticated;
