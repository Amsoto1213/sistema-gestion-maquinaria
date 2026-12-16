-- La obra es la de la máquina (16-dic-2026, PO).
--
-- Antes la obra vivía solo en la asignación de la persona, y el conductor de
-- volqueta elegía la obra de cada viaje. La PO aclaró que la obra es la de la
-- máquina y que se asignan operadores a máquinas, no máquinas a operadores:
--
--   * ubicaciones_equipo: en qué obra está cada máquina, con vigencia (una a la
--     vez por máquina). La mueve la administradora con ubicar_equipo().
--   * La asignación de un operador o conductor toma la obra de su máquina
--     (trigger t05_obra_del_equipo); asignar_operador(persona, máquina) no pide
--     obra. El encargado de combustible sigue asignado a una obra, sin máquina.
--   * Mover una máquina de obra corta la asignación vigente de su operador y
--     abre otra igual en la obra nueva: los reportes conservan la obra de cada
--     momento.
--   * El viaje de volqueta ya no elige obra (se quita 'obra_libre'); el
--     tanqueo toma la obra de la máquina tanqueada, y la del encargado si la
--     máquina no tiene ubicación.
--   * datos_campo ya no manda la lista de obras al conductor.

create table public.ubicaciones_equipo (
  id         uuid primary key default gen_random_uuid(),
  equipo_id  uuid not null references public.equipos (id),
  obra_id    uuid not null references public.obras (id),
  desde      timestamptz not null default now(),
  hasta      timestamptz,
  vigencia   tstzrange generated always as (tstzrange(desde, hasta, '[)')) stored,
  creado_por uuid references public.perfiles (id) default auth.uid(),
  creado_en  timestamptz not null default now(),
  check (hasta is null or hasta > desde),
  constraint ubicaciones_equipo_sin_traslape exclude using gist (equipo_id with =, vigencia with &&)
);
create index ubicaciones_obra_idx on public.ubicaciones_equipo (obra_id);

alter table public.ubicaciones_equipo enable row level security;
-- Como el catálogo de equipos: todos lo leen, solo la administradora escribe.
create policy leer on public.ubicaciones_equipo for select to authenticated using (true);
create policy admin_escribe on public.ubicaciones_equipo for all to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Las máquinas ya asignadas quedan en la obra de su asignación (misma historia).
insert into public.ubicaciones_equipo (equipo_id, obra_id, desde, hasta, creado_por)
select a.equipo_id, a.obra_id, a.desde,
       case when a.desde = max(a.desde) over (partition by a.equipo_id) then null else a.hasta end,
       a.creado_por
from public.asignaciones a
where a.equipo_id is not null;

-- Obra de una máquina en un instante (null si no está ubicada).
create function public.obra_del_equipo(p_equipo uuid, p_en timestamptz default now())
returns uuid language sql stable security definer set search_path = public as $$
  select obra_id from ubicaciones_equipo where equipo_id = p_equipo and vigencia @> p_en limit 1
$$;

-- Asignación con máquina: la obra es la de la máquina. Si la máquina aún no
-- está ubicada (p. ej. el importador), la obra enviada la ubica.
create function public.obra_de_la_asignacion()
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
  else
    raise exception 'La máquina no está en ninguna obra: ubíquela primero';
  end if;
  return new;
end $$;
create trigger t05_obra_del_equipo before insert or update of equipo_id, desde on public.asignaciones
  for each row execute function public.obra_de_la_asignacion();

-- Operador o conductor → máquina. La obra sale de la máquina.
create function public.asignar_operador(p_perfil uuid, p_equipo uuid, p_desde timestamptz default now())
returns uuid language sql security definer set search_path = public as $$
  select asignar(p_perfil, null, p_equipo, p_desde)
$$;

-- Mueve una máquina a otra obra desde [p_desde]. Su operador sigue con ella.
create function public.ubicar_equipo(p_equipo uuid, p_obra uuid, p_desde timestamptz default now())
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
  insert into ubicaciones_equipo (equipo_id, obra_id, desde) values (p_equipo, p_obra, p_desde)
  returning id into v_id;

  -- La asignación vigente de la máquina se parte: hasta p_desde en la obra
  -- vieja, desde p_desde en la nueva (el trigger le pone la obra).
  select * into v_asig from asignaciones where equipo_id = p_equipo and vigencia @> p_desde;
  if found and v_asig.obra_id <> p_obra then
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

-- Viajes: la obra ya no la elige el conductor.
drop trigger t10_contexto on public.viajes_material;
create trigger t10_contexto before insert on public.viajes_material
  for each row execute function public.fijar_contexto_reporte('conductor_id', 'equipo', 'revision');

-- Tanqueo: la obra de la máquina tanqueada (después de t10, que pone la del encargado).
create function public.obra_del_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.obra_id := coalesce(obra_del_equipo(new.equipo_id, new.capturado_en), new.obra_id);
  return new;
end $$;
create trigger t15_obra_del_equipo before insert on public.tanqueos
  for each row execute function public.obra_del_tanqueo();

create or replace function public.datos_campo()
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
                 'operador_id', a.perfil_id, 'operador_nombre', pf.nombre,
                 'obra_id', u.obra_id) order by e.codigo), '[]')
        from equipos e
        join tipos_equipo te on te.codigo = e.tipo
        left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
        left join ubicaciones_equipo u on u.equipo_id = e.id and u.vigencia @> now()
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
    'solicitudes_pendientes', case when v_perfil.rol = 'combustible' then (
        select coalesce(jsonb_agg(to_jsonb(s) order by s.capturado_en), '[]')
        from solicitudes_combustible s where s.estado = 'pendiente' and s.obra_id = v_asig.obra_id) end,
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;

grant execute on function public.asignar_operador(uuid, uuid, timestamptz),
  public.ubicar_equipo(uuid, uuid, timestamptz), public.obra_del_equipo(uuid, timestamptz) to authenticated;
