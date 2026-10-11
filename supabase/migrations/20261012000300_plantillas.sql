-- =============================================================================
-- 0300 · Plantillas de inspección (FT-SST-001), versionadas
-- Un cambio de formato crea una versión nueva; lo ya enviado conserva la suya.
-- =============================================================================

create table public.plantillas_inspeccion (
  id              uuid primary key default gen_random_uuid(),
  familia         public.familia_formato not null,
  codigo_formato  text not null,          -- p. ej. FT-SST-001-EX
  version         int not null check (version > 0),
  titulo          text not null,
  vigente_desde   date not null,
  activa          boolean not null default true,
  creado_en       timestamptz not null default now(),
  unique (familia, version)
);
create unique index plantillas_una_activa_uk on public.plantillas_inspeccion (familia) where activa;

create table public.plantilla_items (
  id             uuid primary key default gen_random_uuid(),
  plantilla_id   uuid not null references public.plantillas_inspeccion (id) on delete cascade,
  numero         smallint not null,
  seccion        text not null,
  seccion_orden  smallint not null,
  texto          text not null,
  critico        boolean not null default false,
  aplica_a       text[],        -- códigos de tipos_equipo; null = aplica a todos
  unique (plantilla_id, numero)
);

create function public.validar_plantilla_item()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.aplica_a is not null and exists (
       select 1 from unnest(new.aplica_a) t(codigo)
       where not exists (select 1 from tipos_equipo te where te.codigo = t.codigo)) then
    raise exception 'aplica_a tiene tipos de equipo que no existen: %', new.aplica_a;
  end if;
  return new;
end $$;
create trigger t10_validar before insert or update on public.plantilla_items
  for each row execute function public.validar_plantilla_item();

-- Ítems de una plantilla que aplican a un equipo concreto
create function public.items_aplicables(p_plantilla uuid, p_equipo uuid)
returns setof public.plantilla_items language sql stable set search_path = public as $$
  select pi.*
  from plantilla_items pi
  join equipos e on e.id = p_equipo
  where pi.plantilla_id = p_plantilla
    and (pi.aplica_a is null or e.tipo = any (pi.aplica_a))
$$;
