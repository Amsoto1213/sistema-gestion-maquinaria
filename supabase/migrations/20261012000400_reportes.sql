-- =============================================================================
-- 0400 · Reportes de campo
-- Reglas comunes a todos:
--   · client_id (UUID del celular) único: reenviar nunca duplica.
--   · capturado_en = hora del celular; recibido_en = hora del servidor.
--   · obra, equipo, persona y fecha los fija el servidor (trigger t10_contexto).
--   · Un reporte que rompe una regla de negocio NO se rechaza: queda 'a_revisar'
--     con su motivo. Rechazar un reporte hecho sin señal es perder el dato.
--     Los CHECK solo cubren lo que un cliente correcto nunca puede mandar.
-- =============================================================================

-- Preoperacional -------------------------------------------------------------------
create table public.preoperacionales (
  id                 uuid primary key default gen_random_uuid(),
  client_id          uuid not null unique,
  operador_id        uuid not null references public.perfiles (id),
  equipo_id          uuid not null references public.equipos (id),
  obra_id            uuid references public.obras (id),
  fecha              date not null,
  plantilla_id       uuid not null references public.plantillas_inspeccion (id),
  lectura_inicial    numeric(10,1),
  lectura_esperada   numeric(10,1),          -- la que tenía el servidor (último final)
  lectura_corregida  boolean not null default false,
  concepto           public.concepto_preop not null,
  turno              text,                   -- hoy sin uso; por si adoptan turnos
  licencia_numero    text,                   -- copia del perfil al momento de firmar
  licencia_vence     date,
  vobo_por           uuid references public.perfiles (id),
  vobo_en            timestamptz,
  vobo_firma_id      uuid references public.firmas (id),
  autorizado_en      timestamptz,            -- RESTR. autorizado por teléfono: hora real
  capturado_en       timestamptz not null,
  recibido_en        timestamptz not null default now(),
  estado             public.estado_reporte not null default 'enviado',
  motivo_revision    text,
  check ((vobo_por is null) = (vobo_en is null) and (vobo_en is null) = (vobo_firma_id is null)),
  check (autorizado_en is null or concepto = 'RESTR')
);
create unique index preop_equipo_dia_uk on public.preoperacionales (equipo_id, fecha) where estado = 'enviado';
create index preop_fecha_idx on public.preoperacionales (fecha);
create index preop_pendiente_vobo_idx on public.preoperacionales (fecha) where vobo_en is null and estado <> 'anulado';

create table public.preoperacional_items (
  id                 uuid primary key default gen_random_uuid(),
  client_id          uuid not null unique,     -- para enlazar su foto en adjuntos
  preoperacional_id  uuid not null references public.preoperacionales (id) on delete cascade,
  plantilla_item_id  uuid not null references public.plantilla_items (id),
  calificacion       public.calificacion not null,
  observacion        text,
  unique (preoperacional_id, plantilla_item_id)
);

-- Una plantilla con preoperacionales enviados ya no se edita: se versiona.
create function public.proteger_plantilla_usada()
returns trigger language plpgsql set search_path = public as $$
begin
  if exists (select 1 from preoperacionales where plantilla_id = old.plantilla_id) then
    raise exception 'La plantilla ya tiene preoperacionales: cree una versión nueva';
  end if;
  return coalesce(new, old);
end $$;
create trigger t20_proteger before update or delete on public.plantilla_items
  for each row execute function public.proteger_plantilla_usada();

-- Control diario -------------------------------------------------------------------
create table public.reportes_diarios (
  id                 uuid primary key default gen_random_uuid(),
  client_id          uuid not null unique,
  operador_id        uuid not null references public.perfiles (id),
  equipo_id          uuid not null references public.equipos (id),
  obra_id            uuid references public.obras (id),
  fecha              date not null,
  preoperacional_id  uuid references public.preoperacionales (id),
  lectura_inicial    numeric(10,1),          -- la pone el servidor: último final del equipo
  lectura_final      numeric(10,1) not null,
  trabajado          numeric(10,1) generated always as (lectura_final - lectura_inicial) stored,
  hubo_standby       boolean not null default false,
  novedades          public.novedad_diaria[] not null default '{}',
  novedad_otro       text,
  observaciones      text,
  firmado_por        uuid references public.perfiles (id),
  firmado_en         timestamptz,
  firma_id           uuid references public.firmas (id),
  capturado_en       timestamptz not null,
  recibido_en        timestamptz not null default now(),
  estado             public.estado_reporte not null default 'enviado',
  motivo_revision    text,
  check ((firmado_por is null) = (firmado_en is null) and (firmado_en is null) = (firma_id is null))
);
create unique index rd_operador_dia_uk on public.reportes_diarios (operador_id, fecha) where estado = 'enviado';
create index rd_equipo_fecha_idx on public.reportes_diarios (equipo_id, fecha desc);
create index rd_pendiente_firma_idx on public.reportes_diarios (fecha) where firmado_en is null and estado <> 'anulado';

-- Solicitudes de combustible ---------------------------------------------------------
create table public.solicitudes_combustible (
  id                       uuid primary key default gen_random_uuid(),
  client_id                uuid not null unique,
  solicitante_id           uuid not null references public.perfiles (id),
  equipo_id                uuid not null references public.equipos (id),
  obra_id                  uuid references public.obras (id),
  nota                     text,
  estado                   public.estado_solicitud not null default 'pendiente',
  atendida_por_tanqueo_id  uuid,
  atendida_en              timestamptz,
  capturado_en             timestamptz not null,
  recibido_en              timestamptz not null default now()
);
create index solicitudes_pendientes_idx on public.solicitudes_combustible (obra_id, capturado_en)
  where estado = 'pendiente';

-- Tanqueos ---------------------------------------------------------------------------
create table public.tanqueos (
  id                  uuid primary key default gen_random_uuid(),
  client_id           uuid not null unique,
  despachado_por      uuid not null references public.perfiles (id),
  obra_id             uuid references public.obras (id),
  equipo_id           uuid not null references public.equipos (id),
  fecha               date not null,
  lectura             numeric(10,1),          -- obligatoria en mayores, opcional en menores
  combustible         public.tipo_combustible not null,
  galones             numeric(7,1) not null check (galones > 0),
  valor_cop           numeric(12,0) check (valor_cop >= 0),
  entregado_a_id      uuid references public.perfiles (id),
  entregado_a_nombre  text,
  capturado_en        timestamptz not null,
  recibido_en         timestamptz not null default now(),
  estado              public.estado_reporte not null default 'enviado',
  motivo_revision     text
);
create index tanqueos_equipo_fecha_idx on public.tanqueos (equipo_id, fecha);
create index tanqueos_obra_fecha_idx on public.tanqueos (obra_id, fecha);

alter table public.solicitudes_combustible
  add constraint solicitudes_tanqueo_fk foreign key (atendida_por_tanqueo_id) references public.tanqueos (id);

-- Viajes de material (un registro por viaje, ADR-04) -----------------------------------
create table public.viajes_material (
  id               uuid primary key default gen_random_uuid(),
  client_id        uuid not null unique,
  conductor_id     uuid not null references public.perfiles (id),
  equipo_id        uuid not null references public.equipos (id),
  obra_id          uuid references public.obras (id),
  fecha            date not null,
  material_id      smallint references public.materiales (id),
  material_otro    text,
  cantera          text,
  m3               numeric(6,2) not null check (m3 >= 0),
  hora_cargue      timestamptz,
  hora_descargue   timestamptz,
  punto_cargue     text,                     -- abscisa o lugar
  punto_descargue  text,
  receptor_nombre  text,                     -- cualquier persona en obra; firma en adjuntos
  observaciones    text,
  capturado_en     timestamptz not null,
  recibido_en      timestamptz not null default now(),
  estado           public.estado_reporte not null default 'enviado',
  motivo_revision  text
);
create index viajes_equipo_fecha_idx on public.viajes_material (equipo_id, fecha);
create index viajes_obra_fecha_idx on public.viajes_material (obra_id, fecha);

-- Adjuntos (fotos, firmas, archivos) ------------------------------------------------
-- El archivo vive en SharePoint (o Supabase Storage como respaldo temporal);
-- aquí solo su identificador. Nunca se guardan URLs de descarga.
-- Lo escribe solo la Edge Function subir-adjunto (service role).
create table public.adjuntos (
  id                 uuid primary key default gen_random_uuid(),
  entidad            public.entidad_adjunto not null,
  entidad_client_id  uuid not null,
  categoria          public.categoria_adjunto not null,
  orden              smallint not null default 1,
  proveedor          public.proveedor_archivo not null,
  drive_id           text,
  item_id            text,
  web_url            text,
  ruta_storage       text,
  nombre_archivo     text,
  mime               text,
  tamano_bytes       int,
  subido_por         uuid references public.perfiles (id),
  creado_en          timestamptz not null default now(),
  unique (entidad, entidad_client_id, categoria, orden),
  check ((proveedor = 'sharepoint' and drive_id is not null and item_id is not null)
      or (proveedor = 'supabase' and ruta_storage is not null))
);
create index adjuntos_entidad_idx on public.adjuntos (entidad_client_id);
