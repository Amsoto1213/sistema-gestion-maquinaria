-- =============================================================================
-- HU-22 (S5): el día de la flota en una pantalla
--
-- tablero_hoy(p_obra?) devuelve en un solo jsonb lo que la administradora mira
-- al llegar: equipos por estado (No apto y Restringido primero), quién no ha
-- enviado preoperacional o control diario hoy, novedades abiertas y vencidas,
-- preoperacionales sin Vo.Bo. (los RESTR. primero), controles diarios sin
-- firma y pedidos de combustible pendientes. "Hoy" es la fecha de Colombia.
-- =============================================================================

create function public.tablero_hoy(p_obra uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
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

    -- Operadores y conductores con máquina que no han enviado el preoperacional de hoy.
    'sin_preoperacional', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'persona', pf.nombre, 'telefono', pf.telefono, 'equipo', e.codigo, 'obra', o.nombre)
             order by o.nombre, pf.nombre), '[]')
        from asignaciones a
        join perfiles pf on pf.id = a.perfil_id and pf.activo
        join equipos e on e.id = a.equipo_id and e.activo
        left join obras o on o.id = a.obra_id
       where a.vigencia @> now() and pf.rol in ('operador', 'volquetero')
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
         and e.estado <> 'fuera_servicio'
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
                          'id', n.id, 'equipo', e.codigo, 'item', pi.texto, 'critico', n.critico,
                          'abierta_en', n.abierta_en, 'vence_en', n.vence_en,
                          'vencida', n.vence_en < now(), 'veces', n.veces_reportada)
                        order by (n.vence_en < now()) desc nulls last, n.critico desc, n.abierta_en)
                        , '[]'))
        from novedades n
        join equipos e on e.id = n.equipo_id
        join plantilla_items pi on pi.id = n.plantilla_item_id
        left join ubicaciones_equipo u on u.equipo_id = n.equipo_id and u.vigencia @> now()
       where n.estado = 'abierta' and (p_obra is null or u.obra_id = p_obra)),

    -- Preoperacionales sin Vo.Bo.: los RESTR. primero, luego los más viejos.
    'vobo_pendientes', (
      select jsonb_build_object(
               'total', count(*),
               'restringidos', count(*) filter (where p.concepto = 'RESTR'),
               'lista', coalesce((jsonb_agg(jsonb_build_object(
                          'id', p.id, 'fecha', p.fecha, 'equipo', e.codigo, 'operador', pf.nombre,
                          'concepto', p.concepto)
                        order by (p.concepto = 'RESTR') desc, p.fecha, e.codigo)), '[]'))
        from preoperacionales p
        join equipos e on e.id = p.equipo_id
        join perfiles pf on pf.id = p.operador_id
       where p.vobo_en is null and p.estado <> 'anulado'
         and (p_obra is null or p.obra_id = p_obra)),

    -- Controles diarios sin la firma de la administradora.
    'firma_pendientes', (
      select jsonb_build_object('total', count(*), 'mas_viejo', min(r.fecha))
        from reportes_diarios r
       where r.firmado_en is null and r.estado <> 'anulado'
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
end $$;

grant execute on function public.tablero_hoy(uuid) to authenticated;
