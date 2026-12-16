-- =============================================================================
-- Combustible como lo despacha H&N (talonario y controles de Mahates y San Jacinto)
--
-- H&N despacha por pesos: 600.000 / 10.880 = 55,147 galones. Con un decimal la suma
-- no cuadra con el recibo de la estación. El talonario trae además el valor
-- unitario y el número de recibo, que sirve para cruzar mientras conviven papel y app.
-- =============================================================================

alter table public.tanqueos
  alter column galones type numeric(8,3),
  add column precio_galon numeric(10,2) check (precio_galon >= 0),
  add column recibo text check (length(recibo) <= 30);

comment on column public.tanqueos.galones is 'Galones despachados, hasta tres decimales (se despacha por pesos)';
comment on column public.tanqueos.precio_galon is 'Precio del galón en ese despacho (cambia de un tanqueo a otro)';
comment on column public.tanqueos.recibo is 'Número del recibo o talonario en papel, si lo hay';

-- Corrección auditada: precio y recibo también se corrigen desde el panel.
create or replace function public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'novedades', 'novedad_otro',
                                       'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id']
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
