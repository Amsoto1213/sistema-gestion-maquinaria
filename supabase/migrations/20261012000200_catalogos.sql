-- =============================================================================
-- 0200 · Catálogos: perfiles, obras, tipos de equipo, equipos, asignaciones,
--        materiales y firmas guardadas
-- =============================================================================

-- Perfiles ---------------------------------------------------------------------
-- Login por usuario sin correo: Auth recibe un correo sintético
-- (<usuario>@<param dominio_usuarios>) que la persona nunca ve.
create table public.perfiles (
  id                  uuid primary key references auth.users (id) on delete restrict,
  usuario             text not null unique check (usuario ~ '^[a-z0-9._-]{3,30}$'),
  nombre              text not null,
  cedula              text unique,
  telefono            text,
  rol                 public.rol_usuario not null,
  licencia_numero     text,            -- licencia de conducción o certificado de competencia
  licencia_categoria  text,
  licencia_vence      date,
  activo              boolean not null default true,
  debe_cambiar_clave  boolean not null default true,
  creado_en           timestamptz not null default now(),
  actualizado_en      timestamptz not null default now()
);
create trigger t_actualizado before update on public.perfiles
  for each row execute function public.tocar_actualizado_en();

-- Ayudas para RLS (security definer para no recursar sobre perfiles)
create function public.mi_rol()
returns public.rol_usuario language sql stable security definer set search_path = public as $$
  select rol from perfiles where id = auth.uid() and activo
$$;

create function public.es_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(mi_rol() = 'admin', false)
$$;

-- Obras ------------------------------------------------------------------------
create table public.obras (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null unique,
  direccion      text,
  activa         boolean not null default true,
  inicio         date,
  cierre         date,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  check (cierre is null or inicio is null or cierre >= inicio)
);
create trigger t_actualizado before update on public.obras
  for each row execute function public.tocar_actualizado_en();

-- Tipos de equipo ----------------------------------------------------------------
-- La familia elige la plantilla del preoperacional. Los menores no tienen familia
-- (no llevan preoperacional: salen del almacén) y usan prefijo para su código.
create table public.tipos_equipo (
  codigo          text primary key check (codigo ~ '^[A-Z_]+$'),
  nombre          text not null,
  clase           public.clase_equipo not null,
  familia         public.familia_formato,
  unidad          public.unidad_lectura not null,
  prefijo_codigo  text check (prefijo_codigo ~ '^[A-Z]{2,4}$'),
  check ((clase = 'menor') = (familia is null))
);

-- Equipos ------------------------------------------------------------------------
create table public.equipos (
  id                     uuid primary key default gen_random_uuid(),
  codigo                 text not null unique check (codigo ~ '^[A-Z]{2,4}-[0-9]{1,3}$'),
  tipo                   text not null references public.tipos_equipo (codigo),
  unidad                 public.unidad_lectura not null,   -- por defecto la del tipo
  marca                  text,
  linea                  text,
  placa                  text,
  modelo_anio            smallint check (modelo_anio between 1950 and 2100),
  motor                  text,
  serie                  text,
  estado_manual          public.estado_equipo not null default 'operativo'
                           check (estado_manual in ('operativo', 'varado', 'mantenimiento', 'fuera_servicio')),
  estado                 public.estado_equipo not null default 'operativo',  -- calculado, no editar
  lectura_base           numeric(10,1),   -- horómetro/km al registrar el equipo
  ultima_lectura         numeric(10,1),   -- caché del último final reportado (prellenado en la app)
  ultima_lectura_en      date,
  proximo_mant_lectura   numeric(10,1),   -- lo llena la administradora hasta que exista E12
  ultimo_mant_fecha      date,
  dispositivo_externo_id text unique,     -- telemetría (Localizamos), fase posterior
  notas                  text,
  activo                 boolean not null default true,
  creado_en              timestamptz not null default now(),
  actualizado_en         timestamptz not null default now()
);
create unique index equipos_placa_uk on public.equipos (upper(placa)) where placa is not null;
create unique index equipos_serie_uk on public.equipos (upper(serie)) where serie is not null;
create index equipos_tipo_idx on public.equipos (tipo);

create function public.equipos_defaults()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.unidad is null then
    select unidad into new.unidad from tipos_equipo where codigo = new.tipo;
  end if;
  new.codigo := upper(new.codigo);
  return new;
end $$;
create trigger t10_defaults before insert or update of tipo, codigo on public.equipos
  for each row execute function public.equipos_defaults();
create trigger t_actualizado before update on public.equipos
  for each row execute function public.tocar_actualizado_en();

-- Siguiente código libre para menores: RAN-01, CAN-03, TRO-12...
create function public.siguiente_codigo(p_prefijo text)
returns text language sql stable set search_path = public as $$
  select upper(p_prefijo) || '-' || lpad((coalesce(max(split_part(codigo, '-', 2)::int), 0) + 1)::text, 2, '0')
  from equipos
  where codigo ~ ('^' || upper(p_prefijo) || '-[0-9]+$')
$$;

-- Asignaciones --------------------------------------------------------------------
-- Persona ↔ obra (y equipo para operador y volquetero). Una vigente por persona
-- y una por equipo en cualquier instante (exclusión sobre el rango de vigencia).
create table public.asignaciones (
  id         uuid primary key default gen_random_uuid(),
  perfil_id  uuid not null references public.perfiles (id),
  equipo_id  uuid references public.equipos (id),
  obra_id    uuid not null references public.obras (id),
  desde      timestamptz not null default now(),
  hasta      timestamptz,
  vigencia   tstzrange generated always as (tstzrange(desde, hasta, '[)')) stored,
  creado_por uuid references public.perfiles (id) default auth.uid(),
  creado_en  timestamptz not null default now(),
  check (hasta is null or hasta > desde),
  constraint asignaciones_persona_sin_traslape
    exclude using gist (perfil_id with =, vigencia with &&),
  constraint asignaciones_equipo_sin_traslape
    exclude using gist (equipo_id with =, vigencia with &&) where (equipo_id is not null)
);
create index asignaciones_obra_idx on public.asignaciones (obra_id);

create function public.validar_asignacion()
returns trigger language plpgsql set search_path = public as $$
declare
  v_rol rol_usuario;
begin
  select rol into v_rol from perfiles where id = new.perfil_id;
  if v_rol in ('operador', 'volquetero') and new.equipo_id is null then
    raise exception 'El rol % necesita un equipo en la asignación', v_rol;
  elsif v_rol = 'combustible' and new.equipo_id is not null then
    raise exception 'El encargado de combustible se asigna a una obra, sin equipo';
  elsif v_rol = 'admin' then
    raise exception 'La administradora no lleva asignación: ve todas las obras';
  end if;
  return new;
end $$;
create trigger t10_validar before insert or update on public.asignaciones
  for each row execute function public.validar_asignacion();

-- Reasignar: cierra la vigente de la persona y la del equipo y abre la nueva.
create function public.asignar(p_perfil uuid, p_obra uuid, p_equipo uuid default null,
                               p_desde timestamptz default now())
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  if not es_admin() then
    raise exception 'Solo la administradora asigna' using errcode = '42501';
  end if;
  update asignaciones set hasta = p_desde
   where hasta is null and desde < p_desde
     and (perfil_id = p_perfil or (p_equipo is not null and equipo_id = p_equipo));
  insert into asignaciones (perfil_id, obra_id, equipo_id, desde)
  values (p_perfil, p_obra, p_equipo, p_desde)
  returning id into v_id;
  return v_id;
end $$;

-- Materiales (volquetas) ------------------------------------------------------------
create table public.materiales (
  id     smallint generated always as identity primary key,
  nombre text not null unique,
  activo boolean not null default true
);

-- Firmas guardadas -----------------------------------------------------------------
-- La administradora dibuja su firma una vez; Vo.Bo. y firma del control diario
-- apuntan a la versión usada, así que cambiarla no altera lo ya firmado.
-- La imagen vive en adjuntos (entidad = 'firma_perfil', entidad_client_id = client_id).
create table public.firmas (
  id        uuid primary key default gen_random_uuid(),
  client_id uuid not null unique default gen_random_uuid(),
  perfil_id uuid not null references public.perfiles (id) default auth.uid(),
  vigente   boolean not null default true,
  creada_en timestamptz not null default now()
);
create unique index firmas_una_vigente_uk on public.firmas (perfil_id) where vigente;

create function public.firmas_retirar_anterior()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update firmas set vigente = false where perfil_id = new.perfil_id and vigente;
  return new;
end $$;
create trigger t10_retirar_anterior before insert on public.firmas
  for each row when (new.vigente) execute function public.firmas_retirar_anterior();
