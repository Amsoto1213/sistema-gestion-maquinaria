-- El Vo.Bo. queda solo para los preoperacionales Restringidos (decisión de
-- Amilcar, 24-dic-2026): es la autorización de la administradora para operar.
-- Ya no pide una firma guardada; queda quién lo dio y a qué hora. Lo ya guardado
-- (Vo.Bo. y firmas anteriores) no se toca.
do $$
declare
  v_check text;
begin
  select conname into strict v_check from pg_constraint
   where conrelid = 'public.preoperacionales'::regclass and contype = 'c'
     and pg_get_constraintdef(oid) like '%vobo_firma_id%';
  execute format('alter table public.preoperacionales drop constraint %I', v_check);
end $$;
alter table public.preoperacionales add constraint preop_vobo_completo
  check ((vobo_por is null) = (vobo_en is null) and (vobo_firma_id is null or vobo_en is not null));

-- p_autorizado_en: hora real si lo autorizó por teléfono.
create or replace function public.dar_vobo_preoperacionales(p_ids uuid[], p_autorizado_en timestamptz default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_n int;
begin
  if not es_admin() then raise exception 'Solo la administradora da Vo.Bo.' using errcode = '42501'; end if;
  update preoperacionales
     set vobo_por = auth.uid(), vobo_en = now(), autorizado_en = p_autorizado_en
   where id = any (p_ids) and concepto = 'RESTR' and vobo_en is null and estado <> 'anulado';
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Igual que en 20270102120000, con solo los Restringidos en vobo_pendientes.
create or replace function public.tablero_hoy(p_obra uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hoy date := fecha_local(now());
begin
  if not es_admin() then raise exception 'Solo la administradora ve el tablero' using errcode = '42501'; end if;

  return jsonb_build_object(
    'fecha', v_hoy,

    -- Equipos activos con su obra y su operador, del peor estado al mejor.
    'equipos', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', e.id, 'codigo', e.codigo, 'tipo', te.nombre, 'estado', e.estado,
               'obra', o.nombre, 'operador', pf.nombre)
             order by case e.estado when 'no_apto' then 1 when 'restringido' then 2 when 'varado' then 3
                                    when 'mantenimiento' then 4 when 'fuera_servicio' then 5 else 6 end, e.codigo), '[]')
        from equipos e
        join tipos_equipo te on te.codigo = e.tipo
        left join ubicaciones_equipo u on u.equipo_id = e.id and u.vigencia @> now()
        left join obras o on o.id = u.obra_id
        left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
        left join perfiles pf on pf.id = a.perfil_id
       where e.activo and (p_obra is null or u.obra_id = p_obra)),

    -- Operadores, conductores y mecánicos con máquina que no han enviado el preoperacional de hoy.
    'sin_preoperacional', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'persona', pf.nombre, 'telefono', pf.telefono, 'equipo', e.codigo, 'obra', o.nombre)
             order by o.nombre, pf.nombre), '[]')
        from asignaciones a
        join perfiles pf on pf.id = a.perfil_id and pf.activo
        join equipos e on e.id = a.equipo_id and e.activo
        left join obras o on o.id = a.obra_id
       where a.vigencia @> now() and pf.rol in ('operador', 'volquetero', 'mecanico')
         and e.estado <> 'fuera_servicio'
         and (p_obra is null or a.obra_id = p_obra)
         and not exists (select 1 from preoperacionales p
                          where p.fecha = v_hoy and p.estado <> 'anulado'
                            and (p.operador_id = a.perfil_id or p.equipo_id = a.equipo_id))),

    -- Operadores con máquina sin el control diario de hoy (lo mandan al terminar la jornada).
    'sin_control_diario', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'persona', pf.nombre, 'telefono', pf.telefono, 'equipo', e.codigo, 'obra', o.nombre)
             order by o.nombre, pf.nombre), '[]')
        from asignaciones a
        join perfiles pf on pf.id = a.perfil_id and pf.activo
        join equipos e on e.id = a.equipo_id and e.activo
        left join obras o on o.id = a.obra_id
       where a.vigencia @> now() and pf.rol = 'operador'
         -- Parada todo el día: no hay horas que reportar.
         and not equipo_parado(e.id, tstzrange(v_hoy::timestamp at time zone 'America/Bogota', now(), '[]'))
         and (p_obra is null or a.obra_id = p_obra)
         and not exists (select 1 from reportes_diarios r
                          where r.fecha = v_hoy and r.estado <> 'anulado'
                            and (r.operador_id = a.perfil_id or r.equipo_id = a.equipo_id))),

    -- Novedades abiertas: vencidas y críticas primero, luego las más viejas.
    'novedades', (
      select jsonb_build_object(
               'abiertas', count(*),
               'vencidas', count(*) filter (where n.vence_en < now()),
               'criticas', count(*) filter (where n.critico),
               'lista', coalesce(jsonb_agg(jsonb_build_object(
                          'id', n.id, 'equipo', e.codigo, 'item', coalesce(pi.texto, n.descripcion), 'origen', n.origen, 'critico', n.critico,
                          'abierta_en', n.abierta_en, 'vence_en', n.vence_en,
                          'vencida', n.vence_en < now(), 'veces', n.veces_reportada)
                        order by (n.vence_en < now()) desc nulls last, n.critico desc, n.abierta_en)
                        , '[]'))
        from novedades n
        join equipos e on e.id = n.equipo_id
        left join plantilla_items pi on pi.id = n.plantilla_item_id
        left join ubicaciones_equipo u on u.equipo_id = n.equipo_id and u.vigencia @> now()
       where n.estado = 'abierta' and (p_obra is null or u.obra_id = p_obra)),

    -- Preoperacionales RESTR. que esperan el Vo.Bo.: los más viejos primero.
    'vobo_pendientes', (
      select jsonb_build_object(
               'total', count(*),
               'restringidos', count(*),
               'lista', coalesce((jsonb_agg(jsonb_build_object(
                          'id', p.id, 'fecha', p.fecha, 'equipo', e.codigo, 'operador', pf.nombre,
                          'concepto', p.concepto)
                        order by p.fecha, e.codigo)), '[]'))
        from preoperacionales p
        join equipos e on e.id = p.equipo_id
        join perfiles pf on pf.id = p.operador_id
       where p.concepto = 'RESTR' and p.vobo_en is null and p.estado <> 'anulado'
         and (p_obra is null or p.obra_id = p_obra)),

    -- Controles diarios sin la firma del representante de la obra (HU-37).
    'firma_pendientes', (
      select jsonb_build_object('total', count(*), 'mas_viejo', min(r.fecha))
        from reportes_diarios r
       where r.representante_firmado_en is null and r.estado <> 'anulado'
         and (p_obra is null or r.obra_id = p_obra)),

    -- Pedidos de combustible pendientes, el más viejo arriba.
    'solicitudes', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', s.id, 'equipo', e.codigo, 'obra', o.nombre, 'solicitante', pf.nombre,
               'nota', s.nota, 'capturado_en', s.capturado_en)
             order by s.capturado_en), '[]')
        from solicitudes_combustible s
        join equipos e on e.id = s.equipo_id
        join perfiles pf on pf.id = s.solicitante_id
        left join obras o on o.id = s.obra_id
       where s.estado = 'pendiente' and (p_obra is null or s.obra_id = p_obra))
  );
end $function$;

-- El resumen R6 mira solo la firma de la obra en los controles diarios.
drop function public.resumen_r6_disciplina_vobo(date, date, int);
create function public.resumen_r6_disciplina_vobo(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, controles int, controles_sin_firma int, firmados_tarde int, hay_atraso boolean)
language sql stable set search_path = public as $$
  with plazo as (select coalesce((param('plazo_firma_dias') #>> '{}')::int, 2) as dias),
  rd as (
    select r.obra_id, count(*)::int n,
           count(*) filter (where r.representante_firmado_en is null)::int sin,
           count(*) filter (where fecha_local(r.representante_firmado_en) > r.fecha + (select dias from plazo))::int tarde
      from reportes_diarios r
     where r.fecha between p_desde and p_hasta and r.estado <> 'anulado'
     group by r.obra_id)
  select coalesce(o.nombre, 'Sin obra'), rd.n, rd.sin, rd.tarde, rd.sin + rd.tarde > 0
    from rd left join obras o on o.id = rd.obra_id
   order by rd.sin desc, 1
$$;

update public.resumenes
   set nombre = 'Firmas de la obra',
       descripcion = 'Controles diarios sin la firma de la obra o firmados tarde',
       columnas = '[
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "controles", "titulo": "Controles diarios", "formato": "numero", "total": true},
  {"campo": "controles_sin_firma", "titulo": "Sin firma", "formato": "numero", "total": true},
  {"campo": "firmados_tarde", "titulo": "Firmados tarde", "formato": "numero", "total": true},
  {"campo": "hay_atraso", "titulo": "Con atraso", "formato": "alerta"}]'::jsonb
 where clave = 'r6_disciplina_vobo';
