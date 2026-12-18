-- =============================================================================
-- Liberar un equipo No apto (HU-09, pedido de Amilcar del 18-dic-2026)
--
-- Antes: la administradora cerraba las novedades críticas en el panel y el
-- equipo volvía a operativo en el servidor, pero el celular seguía bloqueado
-- todo ese día (el bloqueo sale del preoperacional NO APTO del día).
--
-- Ahora:
--   * preoperacionales.liberado_en / liberado_por: cuándo y quién liberó el
--     equipo de ese NO APTO. Se marcan al cerrar la última novedad crítica,
--     sea con cerrar_novedad (una por una) o con liberar_equipo (todas).
--   * liberar_equipo(equipo, OT, mecánico): cierra de una vez las novedades
--     críticas abiertas del equipo. Las no críticas siguen abiertas (el equipo
--     queda Restringido si tiene alguna).
--   * El control diario deja de pedir "solo varado o mantenimiento" si se
--     capturó después de la liberación. No se repite el preoperacional.
-- =============================================================================

alter table public.preoperacionales
  add column liberado_por uuid references public.perfiles (id),
  add column liberado_en  timestamptz,
  add constraint preop_liberado_ck check ((liberado_por is null) = (liberado_en is null)),
  add constraint preop_liberado_no_apto_ck check (liberado_en is null or concepto = 'NO_APTO');

comment on column public.preoperacionales.liberado_en is
  'NO APTO liberado por la administradora (cerró las novedades críticas): desde esta hora el equipo opera sin repetir el preoperacional';

-- Marca liberados los NO APTO del equipo si ya no le queda ninguna novedad crítica abierta.
create function public.marcar_preop_liberados(p_equipo uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_n int;
begin
  if exists (select 1 from novedades where equipo_id = p_equipo and estado = 'abierta' and critico) then
    return 0;
  end if;
  update preoperacionales
     set liberado_por = auth.uid(), liberado_en = now()
   where equipo_id = p_equipo and concepto = 'NO_APTO' and liberado_en is null and estado <> 'anulado';
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Cerrar una novedad: igual que antes, y al cerrar la última crítica libera el NO APTO.
create or replace function public.cerrar_novedad(p_id uuid, p_orden_trabajo text, p_mecanico_nombre text,
                                                 p_corregida_en timestamptz default now(), p_mecanico_id uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_equipo uuid;
begin
  if not es_admin() then raise exception 'Solo la administradora cierra novedades' using errcode = '42501'; end if;
  if nullif(trim(p_orden_trabajo), '') is null then raise exception 'Falta la orden de trabajo'; end if;
  update novedades
     set estado = 'cerrada', orden_trabajo = p_orden_trabajo, mecanico_nombre = p_mecanico_nombre,
         mecanico_id = p_mecanico_id, corregida_en = p_corregida_en,
         cerrada_por = auth.uid(), cerrada_en = now()
   where id = p_id and estado = 'abierta'
  returning equipo_id into v_equipo;
  if v_equipo is null then raise exception 'Novedad inexistente o ya cerrada'; end if;
  perform recalcular_estado_equipo(v_equipo);
  perform marcar_preop_liberados(v_equipo);
end $$;

-- Liberar el equipo: cierra todas sus novedades críticas abiertas con una orden de trabajo.
-- Devuelve cuántas cerró.
create function public.liberar_equipo(p_equipo uuid, p_orden_trabajo text, p_mecanico_nombre text,
                                      p_corregida_en timestamptz default now())
returns int language plpgsql security definer set search_path = public as $$
declare
  v_n int;
begin
  if not es_admin() then raise exception 'Solo la administradora libera equipos' using errcode = '42501'; end if;
  if nullif(trim(p_orden_trabajo), '') is null then raise exception 'Falta la orden de trabajo'; end if;
  if nullif(trim(p_mecanico_nombre), '') is null then raise exception 'Falta el mecánico'; end if;
  update novedades
     set estado = 'cerrada', orden_trabajo = trim(p_orden_trabajo), mecanico_nombre = trim(p_mecanico_nombre),
         corregida_en = coalesce(p_corregida_en, now()), cerrada_por = auth.uid(), cerrada_en = now()
   where equipo_id = p_equipo and estado = 'abierta' and critico;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'Ese equipo no tiene fallas críticas abiertas' using errcode = 'P0001'; end if;
  perform recalcular_estado_equipo(p_equipo);
  perform marcar_preop_liberados(p_equipo);
  return v_n;
end $$;

grant execute on function public.liberar_equipo(uuid, text, text, timestamptz) to authenticated;

-- Control diario: el NO APTO ya liberado no restringe las novedades.
-- Se compara con la hora de captura: un reporte hecho sin señal antes de liberar
-- sigue con la regla aunque llegue después.
create or replace function public.reglas_reporte_diario()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_unidad  unidad_lectura;
  v_max     numeric := coalesce((param('max_horas_dia') #>> '{}')::numeric, 24);
  v_exigir  boolean := coalesce((param('exigir_preoperacional') #>> '{}')::boolean, false);
  v_pre     preoperacionales;
begin
  new.lectura_inicial := lectura_anterior(new.equipo_id, new.fecha);
  select unidad into v_unidad from equipos where id = new.equipo_id;

  if new.lectura_inicial is not null then
    if new.lectura_final < new.lectura_inicial then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision, 'lectura final menor que la anterior');
    elsif v_unidad = 'h' and new.lectura_final - new.lectura_inicial > v_max then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision, 'más de ' || v_max || ' h en un día');
    end if;
  end if;

  if exists (select 1 from reportes_diarios
              where operador_id = new.operador_id and fecha = new.fecha and estado <> 'anulado') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'ya hay un control diario de este operador hoy');
  end if;

  select * into v_pre from preoperacionales
   where equipo_id = new.equipo_id and fecha = new.fecha and estado <> 'anulado'
   order by (estado = 'enviado') desc, capturado_en limit 1;
  if found then
    new.preoperacional_id := v_pre.id;
    if v_pre.concepto = 'NO_APTO'
       and (v_pre.liberado_en is null or v_pre.liberado_en > new.capturado_en)
       and (cardinality(new.novedades) = 0
            or not new.novedades <@ array['varado', 'mantenimiento']::novedad_diaria[]) then
      new.estado := 'a_revisar';
      new.motivo_revision := sumar_motivo(new.motivo_revision,
        'equipo No apto: solo admite novedad varado o mantenimiento');
    end if;
  elsif v_exigir then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin preoperacional del día');
  end if;
  return new;
end $$;
