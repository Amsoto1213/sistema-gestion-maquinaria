-- Ciudad del combustible en el tanqueo (pedido de H&N, 22-dic-2026): dónde se
-- tanqueó o de dónde viene. Es obligatoria, igual que el precio del galón: el
-- celular no deja guardar sin ellos y aquí, si faltan, el tanqueo se guarda y
-- queda a revisar (nunca se rechaza). Los tanqueos anteriores quedan sin ciudad.
alter table public.tanqueos add column ciudad text;
comment on column public.tanqueos.ciudad is 'Ciudad donde se tanqueó o de donde viene el combustible';

CREATE OR REPLACE FUNCTION public.reglas_tanqueo()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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

  -- Con sesión de servicio (importaciones, pruebas) no se juzga el permiso, el precio ni la ciudad.
  if auth.uid() is not null
     and not coalesce(new.equipo_id = any (equipos_de_tanqueo(new.despachado_por, new.capturado_en)), false)
     and not coalesce(new.obra_id = any (obras_de_tanqueo(new.despachado_por, new.capturado_en)), false) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision,
      case when new.equipo_id is null then 'tanqueó a bodega sin ser el encargado de la obra'
           else 'tanqueó una máquina que no tiene autorizada' end);
  end if;

  if auth.uid() is not null and coalesce(new.precio_galon, 0) <= 0 then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin precio del galón');
  end if;

  -- Un texto largo se recorta: por eso no se pierde el tanqueo.
  new.ciudad := nullif(trim(left(trim(new.ciudad), 60)), '');
  if auth.uid() is not null and new.ciudad is null then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin ciudad del combustible');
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
end $function$;

CREATE OR REPLACE FUNCTION public.corregir_reporte(p_tabla text, p_id uuid, p_cambios jsonb, p_motivo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_permitidas text[] := case p_tabla
    when 'reportes_diarios' then array['lectura_final', 'hubo_standby', 'horas_standby', 'novedades', 'novedad_otro',
                                       'actividad_id', 'actividad_otra', 'recibo', 'observaciones', 'estado', 'motivo_revision', 'equipo_id', 'obra_id', 'datos_extra']
    when 'tanqueos'         then array['lectura', 'combustible', 'galones', 'precio_galon', 'ciudad', 'valor_cop', 'recibo', 'pagado_hyn',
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
end $function$;
