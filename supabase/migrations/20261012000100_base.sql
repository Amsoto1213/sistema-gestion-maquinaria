-- =============================================================================
-- 0100 · Base: extensiones, tipos y utilidades
-- Sistema de Gestión de Maquinaria — H&N Constructores
-- =============================================================================

create extension if not exists btree_gist with schema extensions;

-- Roles y catálogos -----------------------------------------------------------
create type public.rol_usuario      as enum ('admin', 'operador', 'combustible', 'volquetero', 'mecanico');
create type public.clase_equipo     as enum ('mayor', 'menor');
create type public.unidad_lectura   as enum ('h', 'km', 'ninguna');
create type public.familia_formato  as enum ('VC', 'VL', 'EX', 'ML', 'CP');

-- Estado del equipo. operativo/varado/mantenimiento/fuera_servicio los pone la
-- administradora (estado_manual); restringido/no_apto salen de las novedades
-- abiertas del preoperacional. equipos.estado es el de mayor prioridad.
create type public.estado_equipo    as enum ('operativo', 'restringido', 'varado', 'mantenimiento', 'no_apto', 'fuera_servicio');

-- Reportes de campo -------------------------------------------------------------
create type public.estado_reporte   as enum ('enviado', 'a_revisar', 'anulado');
create type public.calificacion     as enum ('B', 'M', 'NA');
create type public.concepto_preop   as enum ('APTO', 'RESTR', 'NO_APTO');
create type public.tipo_combustible as enum ('ACPM', 'gasolina');
create type public.novedad_diaria   as enum ('varado', 'varado_combustible', 'pinchado', 'mantenimiento', 'otro');
create type public.estado_solicitud as enum ('pendiente', 'atendida', 'cancelada');

-- Novedades y alertas ----------------------------------------------------------
create type public.estado_novedad   as enum ('abierta', 'cerrada');
create type public.tipo_alerta      as enum ('no_apto', 'restringido', 'novedad_vencida');

-- Archivos ---------------------------------------------------------------------
create type public.entidad_adjunto  as enum ('preoperacional', 'preoperacional_item', 'reporte_diario',
                                             'tanqueo', 'viaje_material', 'firma_perfil', 'novedad');
create type public.categoria_adjunto as enum ('foto', 'firma', 'adjunto');
create type public.proveedor_archivo as enum ('sharepoint', 'supabase');

-- Tablero ----------------------------------------------------------------------
create type public.modo_semana      as enum ('calendario', 'dia_inicio', 'rango');

-- Parámetros del negocio (valores que hoy son reglas fijas y mañana pueden cambiar)
create table public.parametros (
  clave          text primary key,
  valor          jsonb not null,
  descripcion    text,
  actualizado_en timestamptz not null default now()
);

create function public.param(p_clave text)
returns jsonb language sql stable set search_path = public as $$
  select valor from parametros where clave = p_clave
$$;

-- Fecha local (Colombia) de un instante: la "fecha" de cada reporte.
create function public.fecha_local(p_ts timestamptz)
returns date language sql stable set search_path = public as $$
  select (p_ts at time zone coalesce(param('zona_horaria') #>> '{}', 'America/Bogota'))::date
$$;

create function public.tocar_actualizado_en()
returns trigger language plpgsql set search_path = public as $$
begin
  new.actualizado_en := now();
  return new;
end $$;

-- Une motivos de revisión sin perder los anteriores.
create function public.sumar_motivo(p_actual text, p_nuevo text)
returns text language sql immutable set search_path = public as $$
  select case when p_actual is null or p_actual = '' then p_nuevo
              else p_actual || '; ' || p_nuevo end
$$;
