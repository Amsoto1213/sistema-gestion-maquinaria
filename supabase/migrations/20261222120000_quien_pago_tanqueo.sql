-- =============================================================================
-- HU-32 (S7): quién pagó el tanqueo
--
-- H&N no paga directo todos los tanqueos: unos los paga y otros se los cobran
-- después. En la relación de tanqueos lo pagado por H&N se resta del total.
--   * tanqueos.pagado_hyn: true = lo pagó H&N; false = lo cobran después;
--     null = sin marcar (nadie lo ha dicho todavía). Sin marcar no queda a
--     revisar: muchas veces se sabe días después.
--   * marcar_pago_tanqueos: la administradora marca varios a la vez.
-- =============================================================================

alter table public.tanqueos add column pagado_hyn boolean;
comment on column public.tanqueos.pagado_hyn is
  'true = lo pagó H&N; false = lo cobran después; null = sin marcar (HU-32)';

-- Varios tanqueos de una vez. Queda en la auditoría como cualquier corrección.
-- p_pagado null los deja otra vez sin marcar. Los anulados no se tocan.
-- Devuelve cuántos cambiaron.
create function public.marcar_pago_tanqueos(p_ids uuid[], p_pagado boolean)
returns integer language plpgsql security definer set search_path = public as $$
declare
  v_n integer;
begin
  if not es_admin() then
    raise exception 'Solo la administradora marca quién pagó' using errcode = '42501';
  end if;
  perform set_config('app.motivo', 'Se marcó quién pagó el tanqueo', true);
  update tanqueos
     set pagado_hyn = p_pagado
   where id = any (p_ids)
     and estado <> 'anulado'
     and pagado_hyn is distinct from p_pagado;
  get diagnostics v_n = row_count;
  perform set_config('app.motivo', '', true);
  return v_n;
end $$;
grant execute on function public.marcar_pago_tanqueos(uuid[], boolean) to authenticated;

-- Corrección auditada: quién pagó también se corrige desde el detalle.
create or replace function public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'novedades', 'novedad_otro',
                                       'actividad_id', 'actividad_otra', 'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id']
    when 'tanqueos'         then array['lectura', 'combustible', 'galones', 'precio_galon', 'valor_cop', 'recibo', 'pagado_hyn',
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
