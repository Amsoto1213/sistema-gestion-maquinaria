-- =============================================================================
-- Viajes y obras según los archivos de H&N (MTO-FTO-009, MTO-PRC-003, horas máquina)
--   * canteras: lista de canteras de H&N para sugerir en el viaje (el campo
--     sigue siendo texto: el conductor puede escribir otra).
--   * viajes_material.recibo: número de la remisión en papel, para cruzar.
--   * obras.contratista: para quién se trabaja (UT SLG 23, Construarquing…),
--     columna CONTRATISTA del control de horas; sirve para el cobro.
-- =============================================================================

create table public.canteras (
  id     smallint generated always as identity primary key,
  nombre text not null unique check (length(nombre) <= 60),
  orden  smallint not null default 100,
  activo boolean not null default true
);
alter table public.canteras enable row level security;
revoke all on public.canteras from anon;
create policy leer_activos on public.canteras for select to authenticated
  using (public.mi_rol() is not null);
create policy admin_escribe on public.canteras for all to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Las del control de viajes de H&N (MTO-FTO-009). "Obra" = retiro desde la misma obra.
insert into public.canteras (nombre, orden) values
  ('Obra', 1),
  ('Arroyo Hondo', 10), ('Paraíso', 10), ('Caimital', 10), ('Agrominería', 10), ('Cimaco', 10),
  ('Canteco', 10), ('Agrecar', 10), ('Colón', 10), ('Villa Fátima', 10)
on conflict (nombre) do nothing;

alter table public.viajes_material
  add column recibo text check (length(recibo) <= 30);
comment on column public.viajes_material.recibo is 'Número de la remisión o recibo en papel (MTO-PRC-003)';

alter table public.obras
  add column contratista text check (length(contratista) <= 120);
comment on column public.obras.contratista is 'Contratista o cliente de la obra (columna CONTRATISTA del control de horas)';

-- datos_campo: el conductor baja las canteras.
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
    -- Conductor: canteras conocidas (sugerencias; puede escribir otra)
    'canteras', case when v_perfil.rol = 'volquetero' then (
        select coalesce(jsonb_agg(nombre order by orden, nombre), '[]')
        from canteras where activo) end,
    -- Operador: actividades del control diario (MTO-PRC-003)
    'actividades', case when v_perfil.rol = 'operador' then (
        select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by orden, nombre), '[]')
        from actividades where activo) end,
    'solicitudes_pendientes', case when v_perfil.rol = 'combustible' then (
        select coalesce(jsonb_agg(to_jsonb(s) order by s.capturado_en), '[]')
        from solicitudes_combustible s where s.estado = 'pendiente' and s.obra_id = v_asig.obra_id) end,
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $$;

-- Corrección auditada: el recibo del viaje también se corrige.
create or replace function public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'novedades', 'novedad_otro',
                                       'actividad_id', 'actividad_otra', 'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id']
    when 'tanqueos'         then array['lectura', 'combustible', 'galones', 'precio_galon', 'valor_cop', 'recibo',
                                       'entregado_a_id', 'entregado_a_nombre', 'estado', 'motivo_revision', 'equipo_id', 'obra_id']
    when 'viajes_material'  then array['material_id', 'material_otro', 'cantera', 'm3', 'hora_cargue',
                                       'hora_descargue', 'punto_cargue', 'punto_descargue', 'receptor_nombre',
                                       'recibo', 'observaciones', 'estado', 'motivo_revision', 'obra_id']
    when 'preoperacionales' then array['lectura_inicial', 'estado', 'motivo_revision', 'obra_id']
  end;
  v_sets text;
begin
  if not es_admin() then raise exception 'Solo la administradora corrige' using errcode = '42501'; end if;
  if v_permitidas is null then raise exception 'Tabla no corregible: %', p_tabla; end if;
  if nullif(trim(p_motivo), '') is null then raise exception 'El motivo es obligatorio'; end if;
  if exists (select 1 from jsonb_object_keys(p_cambios) k where k <> all (v_permitidas)) then
    raise exception 'Columnas no editables en %: %', p_tabla, p_cambios;
  end if;

  select string_agg(format('%I = r.%I', k, k), ', ') into v_sets from jsonb_object_keys(p_cambios) k;
  perform set_config('app.motivo', p_motivo, true);
  execute format('update public.%I t set %s from jsonb_populate_record(null::public.%I, $1) r where t.id = $2',
                 p_tabla, v_sets, p_tabla)
    using p_cambios, p_id;
  perform set_config('app.motivo', '', true);
end $$;
