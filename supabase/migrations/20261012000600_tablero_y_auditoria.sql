-- =============================================================================
-- 0600 · Tablero configurable (HU-29/30) y auditoría (HU-23)
-- =============================================================================

-- Catálogo de resúmenes -----------------------------------------------------------------
-- La administradora activa, oculta y ordena. Un resumen nuevo = una función SQL
-- (resumen_<clave>(desde date, hasta date, dia_inicio int)) + una fila aquí.
-- El panel lo pinta con un componente genérico a partir de "columnas".
create table public.resumenes (
  clave        text primary key check (clave ~ '^[a-z0-9_]+$'),
  nombre       text not null,
  descripcion  text,
  funcion      text not null check (funcion ~ '^[a-z_][a-z0-9_]*$'),
  columnas     jsonb not null default '[]',   -- [{campo, titulo, formato}]
  activo       boolean not null default false,
  orden        smallint not null,
  creado_en    timestamptz not null default now()
);

create table public.preferencias_tablero (
  perfil_id       uuid primary key references public.perfiles (id) default auth.uid(),
  modo_semana     public.modo_semana not null default 'calendario',
  dia_inicio      smallint not null default 1 check (dia_inicio between 1 and 7),  -- ISO: 1 = lunes
  actualizado_en  timestamptz not null default now()
);
create trigger t_actualizado before update on public.preferencias_tablero
  for each row execute function public.tocar_actualizado_en();

-- Inicio de la semana que contiene p_fecha, con la semana empezando en p_dia_inicio.
-- calendario → 1 (lunes); corte de obra jueves→miércoles → 4.
create function public.inicio_semana(p_fecha date, p_dia_inicio int default 1)
returns date language sql immutable set search_path = public as $$
  select p_fecha - ((extract(isodow from p_fecha)::int - p_dia_inicio + 7) % 7)
$$;

-- Auditoría ----------------------------------------------------------------------------
-- Toda corrección o anulación guarda quién, cuándo, valor anterior, nuevo y motivo.
-- El motivo llega por set_config('app.motivo', '...', true) dentro de la RPC que corrige.
create table public.auditoria (
  id           bigint generated always as identity primary key,
  tabla        text not null,
  registro_id  uuid not null,
  operacion    text not null check (operacion in ('UPDATE', 'DELETE')),
  antes        jsonb,
  despues      jsonb,
  motivo       text,
  hecho_por    uuid,
  hecho_en     timestamptz not null default now()
);
create index auditoria_registro_idx on public.auditoria (tabla, registro_id);

create function public.auditar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_old jsonb := to_jsonb(old);
  v_new jsonb := case when tg_op = 'UPDATE' then to_jsonb(new) end;
  v_antes jsonb;
  v_despues jsonb;
begin
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(k, v_old -> k), jsonb_object_agg(k, v_new -> k)
      into v_antes, v_despues
    from jsonb_object_keys(v_new) k
    where v_new -> k is distinct from v_old -> k
      and k <> 'actualizado_en'
      -- en equipos, lo que calculan los triggers no es una corrección
      and not (tg_table_name = 'equipos' and k in ('estado', 'ultima_lectura', 'ultima_lectura_en'));
    if v_antes is null then return null; end if;   -- nada cambió
  else
    v_antes := v_old;
  end if;
  insert into auditoria (tabla, registro_id, operacion, antes, despues, motivo, hecho_por)
  values (tg_table_name, (v_old ->> 'id')::uuid, tg_op, v_antes, v_despues,
          nullif(current_setting('app.motivo', true), ''), auth.uid());
  return null;
end $$;

do $$
declare t text;
begin
  foreach t in array array['preoperacionales', 'preoperacional_items', 'reportes_diarios', 'tanqueos',
                           'viajes_material', 'equipos', 'asignaciones', 'novedades', 'perfiles']
  loop
    execute format('create trigger t90_auditar after update or delete on public.%I
                    for each row execute function public.auditar()', t);
  end loop;
end $$;

-- Corrección de un reporte por la administradora (base de HU-23).
-- p_cambios: {"columna": valor, ...}. Solo columnas editables; motivo obligatorio.
create function public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'novedades', 'novedad_otro',
                                       'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id']
    when 'tanqueos'         then array['lectura', 'combustible', 'galones', 'valor_cop', 'entregado_a_id',
                                       'entregado_a_nombre', 'estado', 'motivo_revision', 'equipo_id', 'obra_id']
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
