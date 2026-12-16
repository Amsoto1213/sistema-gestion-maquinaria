-- =============================================================================
-- Control diario según el procedimiento MTO-PRC-003 de H&N (aprobado el 8-oct-2026)
--
-- El procedimiento pide en el registro de horas: actividad ejecutada, ingeniero o
-- responsable de la obra, novedades separando lluvia, falta de acceso y espera por
-- falta de frente, y tarifa por hora cuando aplique al control económico.
--   * actividades: lista corta para el operador (más "otra" en texto).
--   * novedad_diaria: lluvia, sin_acceso, sin_frente.
--   * obras.responsable: ingeniero o residente de la obra; sale solo en el reporte.
--   * tarifas_equipo: valor hora máquina (rendimiento y costos, S5). Solo la administradora.
-- Nada de esto rechaza un reporte: sin actividad llega igual (regla 3).
-- =============================================================================

alter type public.novedad_diaria add value if not exists 'lluvia';
alter type public.novedad_diaria add value if not exists 'sin_acceso';
alter type public.novedad_diaria add value if not exists 'sin_frente';

create table public.actividades (
  id     smallint generated always as identity primary key,
  nombre text not null unique,
  orden  smallint not null default 100,
  activo boolean not null default true
);
alter table public.actividades enable row level security;
revoke all on public.actividades from anon;
create policy leer_activos on public.actividades for select to authenticated
  using (public.mi_rol() is not null);
create policy admin_escribe on public.actividades for all to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Las más frecuentes del control de horas de H&N (MTO-FTO-007, 4.202 registros).
-- "Standby", "no se laboró" y "lluvia" no son actividades: van en standby y novedades.
insert into public.actividades (nombre, orden) values
  ('Excavación', 1),
  ('Excavación de zanja o tubería', 2),
  ('Cargue de volqueta', 3),
  ('Traslado de material', 4),
  ('Retiro de material sobrante', 5),
  ('Compactación', 6),
  ('Relleno y cierre de excavación', 7),
  ('Limpieza de canal', 8),
  ('Conformación y seriado de vía', 9),
  ('Mezcla de suelo cemento', 10),
  ('Demolición', 11),
  ('Traslado de concreto', 12);

alter table public.reportes_diarios
  add column actividad_id   smallint references public.actividades (id),
  add column actividad_otra text check (length(actividad_otra) <= 200);

alter table public.obras
  add column responsable text check (length(responsable) <= 120);
comment on column public.obras.responsable is 'Ingeniero o residente de la obra (MTO-PRC-003); aparece en el control diario';

-- Tarifa en tabla aparte: equipos la lee cualquier usuario activo y el valor hora
-- es dato del negocio, solo para la administradora.
create table public.tarifas_equipo (
  equipo_id      uuid primary key references public.equipos (id) on delete cascade,
  tarifa_hora    numeric(12,0) not null check (tarifa_hora >= 0),
  actualizado_en timestamptz not null default now()
);
comment on table public.tarifas_equipo is 'Valor hora máquina en pesos (lista de maquinaria de H&N). Solo admin.';
alter table public.tarifas_equipo enable row level security;
revoke all on public.tarifas_equipo from anon;
create policy solo_admin on public.tarifas_equipo for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
create trigger t_actualizado before update on public.tarifas_equipo
  for each row execute function public.tocar_actualizado_en();

-- Tarifas de la lista de maquinaria de H&N (MTO-FTO-007, hoja LISTA_DE_MAQUINARIA)
insert into public.tarifas_equipo (equipo_id, tarifa_hora)
select e.id, t.valor
  from public.equipos e
  join (values ('MINICARGADOR', 90000), ('MINIEXCAVADORA', 125000), ('RETROEXCAVADORA', 140000),
               ('RODILLO_TANDEM', 100000)) t (tipo, valor) on t.tipo = e.tipo
on conflict (equipo_id) do nothing;

-- datos_campo: el operador baja la lista de actividades.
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

-- Corrección auditada: la actividad también se corrige desde el panel.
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
                                       'observaciones', 'estado', 'motivo_revision', 'obra_id']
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
