-- =============================================================================
-- HU-34 (S7): recibo en el control diario, tanqueo a bodega y dos avisos
--
--   * reportes_diarios.recibo: número del recibo de horas en papel. Opcional.
--   * tanqueos.equipo_id vacío = Bodega: combustible que el encargado lleva a la
--     bodega de su obra. Sin máquina no hay horómetro ni consumo de equipo
--     (rendimiento_equipos agrupa por máquina); sí suma en lo despachado en la obra.
--   * Llegan a revisar, nunca rechazados (regla 3): una lectura menor que la del
--     tanqueo anterior de la máquina y un recibo repetido (tanqueos: en la misma
--     obra; control diario: en la misma máquina).
-- =============================================================================

alter table public.reportes_diarios add column recibo text;
comment on column public.reportes_diarios.recibo is 'Número del recibo de horas en papel, para cruzar (HU-34)';

alter table public.tanqueos alter column equipo_id drop not null;
comment on column public.tanqueos.equipo_id is 'Máquina tanqueada; vacío = Bodega de la obra del encargado (HU-34)';

-- "0140", " 140" y "140" son el mismo recibo. Vacío = null: no se compara.
create function public.recibo_normal(p text)
returns text language sql immutable set search_path = public as $$
  select nullif(regexp_replace(upper(regexp_replace(p, '\s', '', 'g')), '^0+(?=.)', ''), '')
$$;

-- Reglas del tanqueo ---------------------------------------------------------------------
create or replace function public.reglas_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_anterior numeric;
begin
  -- Bodega: no hay máquina, así que tampoco horómetro.
  if new.equipo_id is null then new.lectura := null; end if;

  if new.lectura is null and exists (
       select 1 from equipos e join tipos_equipo te on te.codigo = e.tipo
        where e.id = new.equipo_id and te.clase = 'mayor') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'equipo mayor sin horómetro o km');
  end if;

  -- Con sesión de servicio (importaciones, pruebas) no se juzga el permiso ni el precio.
  if auth.uid() is not null
     and not coalesce(new.equipo_id = any (equipos_de_tanqueo(new.despachado_por, new.capturado_en)), false)
     and not coalesce(new.obra_id = any (obras_de_tanqueo(new.despachado_por, new.capturado_en)), false) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision,
      case when new.equipo_id is null then 'tanqueó a bodega sin ser el encargado de la obra'
           else 'tanqueó una máquina que no tiene autorizada' end);
  end if;

  if auth.uid() is not null and new.precio_galon is null then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin precio del galón');
  end if;

  if new.entregado_a_id is not null and new.entregado_a_id = new.despachado_por then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'despachó y recibió la misma persona');
  end if;
  -- El horómetro no retrocede: contra el último tanqueo anterior de la máquina.
  if auth.uid() is not null and new.lectura is not null then
    select lectura into v_anterior from tanqueos
     where equipo_id = new.equipo_id and estado <> 'anulado' and lectura is not null
       and capturado_en < new.capturado_en and client_id <> new.client_id
     order by capturado_en desc limit 1;
    if new.lectura < v_anterior then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision,
        'lectura menor que la del tanqueo anterior (' || replace(trim_scale(v_anterior)::text, '.', ',') || ')');
    end if;
  end if;

  if auth.uid() is not null and exists (
       select 1 from tanqueos
        where recibo_normal(recibo) = recibo_normal(new.recibo) and estado <> 'anulado'
          and obra_id is not distinct from new.obra_id and client_id <> new.client_id) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'recibo repetido en otro tanqueo de la obra');
  end if;
  return new;
end $$;

-- Recibo repetido en el control diario -----------------------------------------------------
create function public.revisar_recibo_diario()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and exists (
       select 1 from reportes_diarios
        where equipo_id = new.equipo_id and recibo_normal(recibo) = recibo_normal(new.recibo)
          and estado <> 'anulado' and client_id <> new.client_id) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'recibo repetido en otro control de la máquina');
  end if;
  return new;
end $$;
create trigger t25_recibo before insert on public.reportes_diarios
  for each row execute function public.revisar_recibo_diario();

-- R8: lo que fue a bodega sale en su propio renglón ------------------------------------------
create or replace function public.resumen_r8_combustible_despachado(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, equipo text, combustible text, tanqueos int, galones numeric, galones_anterior numeric,
               variacion numeric, costo numeric)
language sql stable set search_path = public as $$
  with act as (
    select t.obra_id, t.equipo_id, t.combustible, count(*)::int n, sum(t.galones) gal,
           sum(coalesce(t.valor_cop, round(t.galones * t.precio_galon))) costo
      from tanqueos t
     where t.fecha between p_desde and p_hasta and t.estado <> 'anulado'
     group by t.obra_id, t.equipo_id, t.combustible),
  ant as (
    select t.obra_id, t.equipo_id, t.combustible, sum(t.galones) gal
      from tanqueos t
     where t.fecha between p_desde - (p_hasta - p_desde + 1) and p_desde - 1 and t.estado <> 'anulado'
     group by t.obra_id, t.equipo_id, t.combustible)
  select coalesce(o.nombre, 'Sin obra'), coalesce(e.codigo, 'Bodega'),
         case a.combustible::text when 'gasolina' then 'Gasolina' else 'ACPM' end,
         a.n, a.gal, p.gal,
         case when p.gal > 0 then round(a.gal / p.gal - 1, 3) end,
         a.costo
    from act a
    left join equipos e on e.id = a.equipo_id
    left join obras o on o.id = a.obra_id
    left join ant p on p.obra_id is not distinct from a.obra_id and p.equipo_id is not distinct from a.equipo_id and p.combustible = a.combustible
   order by 1, a.gal desc, 2
$$;

-- Corrección auditada, ahora también del recibo de horas ----------------------------------------
create or replace function public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'novedades', 'novedad_otro',
                                       'actividad_id', 'actividad_otra', 'recibo', 'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id', 'datos_extra']
    when 'tanqueos'         then array['lectura', 'combustible', 'galones', 'precio_galon', 'valor_cop', 'recibo', 'pagado_hyn',
                                       'entregado_a_id', 'entregado_a_nombre', 'estado', 'motivo_revision', 'equipo_id', 'obra_id', 'datos_extra']
    when 'viajes_material'  then array['material_id', 'material_otro', 'cantera', 'm3', 'hora_cargue',
                                       'hora_descargue', 'punto_cargue', 'punto_descargue', 'receptor_nombre',
                                       'recibo', 'observaciones', 'estado', 'motivo_revision', 'obra_id', 'datos_extra']
    when 'preoperacionales' then array['lectura_inicial', 'estado', 'motivo_revision', 'obra_id']
  end;
  v_sets text;
  v_extra jsonb;
begin
  if not es_admin() then raise exception 'Solo la administradora corrige' using errcode = '42501'; end if;
  if v_permitidas is null then raise exception 'Tabla no corregible: %', p_tabla; end if;
  if nullif(trim(p_motivo), '') is null then raise exception 'El motivo es obligatorio'; end if;
  if exists (select 1 from jsonb_object_keys(p_cambios) k where k <> all (v_permitidas)) then
    raise exception 'Columnas no editables en %: %', p_tabla, p_cambios;
  end if;

  -- Los ítems configurables llegan solo con lo que cambió: se suman a lo ya
  -- respondido, y null borra esa respuesta.
  if p_cambios ? 'datos_extra' then
    if jsonb_typeof(p_cambios -> 'datos_extra') <> 'object' then
      raise exception 'Los ítems del formulario no llegaron bien' using errcode = 'P0001';
    end if;
    execute format('select datos_extra from public.%I where id = $1 for update', p_tabla) into v_extra using p_id;
    p_cambios := jsonb_set(p_cambios, '{datos_extra}',
                           jsonb_strip_nulls(coalesce(v_extra, '{}') || (p_cambios -> 'datos_extra')));
  end if;

  select string_agg(format('%I = r.%I', k, k), ', ') into v_sets from jsonb_object_keys(p_cambios) k;
  perform set_config('app.motivo', p_motivo, true);
  execute format('update public.%I t set %s from jsonb_populate_record(null::public.%I, $1) r where t.id = $2',
                 p_tabla, v_sets, p_tabla)
    using p_cambios, p_id;
  perform set_config('app.motivo', '', true);
end $$;
