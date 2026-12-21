-- =============================================================================
-- HU-31 · Permiso para tanquear por máquina (21-dic-2026, PO)
--
-- Amilcar: "es mejor que sea por máquina, que puedan ser varias". La
-- administradora elige una o varias máquinas por persona, con fecha de fin
-- opcional, en lugar de obras.
--
--   * Los permisos por obra se cierran desde ahora (los que iban a empezar se
--     borran). Decidido por Amilcar el 21-dic: se vuelven a dar por máquina.
--     Las filas viejas se quedan como historial: quien tuvo un permiso puede
--     seguir subiendo un tanqueo hecho sin señal, que llega a revisar.
--   * Encargado de combustible: sigue tanqueando todo lo de su obra, más las
--     máquinas de sus permisos.
--   * Operador o conductor con permiso: solo las máquinas de sus permisos,
--     estén en la obra que estén o sin obra fija.
--   * Un tanqueo de una máquina que no tiene autorizada llega a revisar; igual
--     que el de su propia máquina (despacha y recibe la misma persona).
--   * La obra del tanqueo sigue siendo la de la máquina (t15).
-- =============================================================================

-- 1. Cerrar los permisos por obra
delete from public.permisos_tanqueo where desde > now();
update public.permisos_tanqueo set hasta = now() where hasta is null or hasta > now();

-- 2. Permiso por máquina
alter table public.permisos_tanqueo alter column obra_id drop not null;
alter table public.permisos_tanqueo add column equipo_id uuid references public.equipos (id);
-- Toda fila nueva es por máquina; las viejas (por obra, ya cerradas) no se tocan.
alter table public.permisos_tanqueo
  add constraint permisos_tanqueo_por_maquina check (equipo_id is not null and obra_id is null) not valid;
alter table public.permisos_tanqueo
  add constraint permisos_tanqueo_maquina_sin_traslape
    exclude using gist (perfil_id with =, equipo_id with =, vigencia with &&);
create index permisos_tanqueo_equipo_idx on public.permisos_tanqueo (equipo_id);

comment on table public.permisos_tanqueo is
  'HU-31: máquinas que una persona puede tanquear, con vigencia. Solo la administradora los da o los cierra. '
  'Las filas con obra_id son permisos por obra cerrados el 21-dic-2026 (historial)';
comment on column public.permisos_tanqueo.obra_id is 'Solo historial: permiso por obra, anterior al 21-dic-2026';
comment on column public.permisos_tanqueo.equipo_id is 'Máquina que puede tanquear';

-- 3. Obras de tanqueo = solo la del encargado de combustible
create or replace function public.obras_de_tanqueo(p_perfil uuid, p_ts timestamptz default now())
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct a.obra_id), '{}')
    from asignaciones a join perfiles p on p.id = a.perfil_id
   where a.perfil_id = p_perfil and p.rol = 'combustible' and a.obra_id is not null and a.vigencia @> p_ts
$$;

-- Máquinas que [p_perfil] puede tanquear en [p_ts] por permiso.
create function public.equipos_de_tanqueo(p_perfil uuid, p_ts timestamptz default now())
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct pt.equipo_id), '{}')
    from permisos_tanqueo pt
   where pt.perfil_id = p_perfil and pt.equipo_id is not null and pt.vigencia @> p_ts
$$;
revoke execute on function public.equipos_de_tanqueo(uuid, timestamptz) from public, anon;

-- 4. Reglas del tanqueo (después de t10 y t15: ya tiene persona y obra de la máquina).
create or replace function public.reglas_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.lectura is null and exists (
       select 1 from equipos e join tipos_equipo te on te.codigo = e.tipo
        where e.id = new.equipo_id and te.clase = 'mayor') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'equipo mayor sin horómetro o km');
  end if;

  -- Con sesión de servicio (importaciones, pruebas) no se juzga el permiso ni el precio.
  if auth.uid() is not null
     and not (new.equipo_id = any (equipos_de_tanqueo(new.despachado_por, new.capturado_en)))
     and not coalesce(new.obra_id = any (obras_de_tanqueo(new.despachado_por, new.capturado_en)), false) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'tanqueó una máquina que no tiene autorizada');
  end if;

  if auth.uid() is not null and new.precio_galon is null then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin precio del galón');
  end if;

  if new.entregado_a_id is not null and new.entregado_a_id = new.despachado_por then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'despachó y recibió la misma persona');
  end if;
  return new;
end $$;

-- 5. datos_campo: quien tiene permiso baja solo sus máquinas y sus pedidos.
--    'tanquea' le dice a la app si muestra la pestaña Tanquear, 'equipos_tanqueo'
--    trae los ids de sus máquinas autorizadas y 'obras_tanqueo'
--    sigue saliendo (obra del encargado, u obras de sus máquinas) para las apps viejas.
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
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;
