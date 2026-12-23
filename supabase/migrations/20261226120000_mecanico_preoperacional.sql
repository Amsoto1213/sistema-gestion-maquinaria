-- El mecánico hace el preoperacional (decisión de H&N, 22-dic-2026).
--
-- Conserva su rol. En la app solo hace el preoperacional de la máquina o el
-- vehículo que tenga asignado, y tanquea las máquinas que la administradora le
-- autorice (el permiso por máquina ya servía para cualquier rol). No hace
-- control diario ni viajes, y no hay reporte de mantenimiento por ahora.
--
-- Solo cambian las listas de roles; lo demás de cada función queda igual.

CREATE OR REPLACE FUNCTION public.enviar_preoperacional(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rol       rol_usuario := mi_rol();
  v_existente preoperacionales;
  v_pre       preoperacionales;
  v_crit_m    int;
  v_m         int;
  v_faltan    int;
  v_sin_obs   int;
  v_concepto  concepto_preop;
  v_plazo     interval := make_interval(hours => coalesce((param('plazo_restr_horas') #>> '{}')::int, 72));
  v_item      record;
  v_nov       novedades;
  v_lista     text;
begin
  if v_rol is null or v_rol not in ('operador', 'volquetero', 'mecanico') then
    raise exception 'Solo operadores, conductores y mecánicos envían preoperacional' using errcode = '42501';
  end if;

  select * into v_existente from preoperacionales where client_id = (p ->> 'client_id')::uuid;
  if found then
    return jsonb_build_object('id', v_existente.id, 'concepto', v_existente.concepto,
                              'estado', v_existente.estado, 'duplicado', true);
  end if;

  -- Ítems recibidos, unidos a la plantilla (los de otra plantilla son error del cliente)
  if to_regclass('pg_temp._items') is not null then drop table pg_temp._items; end if;
  create temp table _items on commit drop as
    select (i ->> 'client_id')::uuid             as client_id,
           pi.id                                 as plantilla_item_id,
           (i ->> 'calificacion')::calificacion  as calificacion,
           nullif(trim(i ->> 'observacion'), '') as observacion,
           pi.critico, pi.numero, pi.texto
    from jsonb_array_elements(p -> 'items') i
    left join plantilla_items pi
      on pi.id = (i ->> 'plantilla_item_id')::uuid and pi.plantilla_id = (p ->> 'plantilla_id')::uuid;
  if exists (select 1 from _items where plantilla_item_id is null) then
    raise exception 'Hay ítems que no pertenecen a la plantilla %', p ->> 'plantilla_id';
  end if;

  select count(*) filter (where calificacion = 'M' and critico),
         count(*) filter (where calificacion = 'M'),
         count(*) filter (where calificacion = 'M' and observacion is null)
    into v_crit_m, v_m, v_sin_obs
  from _items;
  v_concepto := case when v_crit_m > 0 then 'NO_APTO' when v_m > 0 then 'RESTR' else 'APTO' end;

  insert into preoperacionales (client_id, operador_id, equipo_id, fecha, plantilla_id,
                                lectura_inicial, lectura_corregida, concepto, turno, capturado_en)
  values ((p ->> 'client_id')::uuid, auth.uid(), (p ->> 'equipo_id')::uuid,
          fecha_local((p ->> 'capturado_en')::timestamptz), (p ->> 'plantilla_id')::uuid,
          (p ->> 'lectura_inicial')::numeric, coalesce((p ->> 'lectura_corregida')::boolean, false),
          v_concepto, p ->> 'turno', (p ->> 'capturado_en')::timestamptz)
  returning * into v_pre;

  insert into preoperacional_items (client_id, preoperacional_id, plantilla_item_id, calificacion, observacion)
  select client_id, v_pre.id, plantilla_item_id, calificacion, observacion from _items;

  -- Completo contra los ítems que aplican a ESTE equipo (el trigger pudo cambiar el equipo)
  select count(*) into v_faltan
  from items_aplicables(v_pre.plantilla_id, v_pre.equipo_id) a
  where not exists (select 1 from _items i where i.plantilla_item_id = a.id);
  if v_faltan > 0 or v_sin_obs > 0 then
    update preoperacionales
       set estado = 'a_revisar',
           motivo_revision = sumar_motivo(motivo_revision, concat_ws('; ',
             case when v_faltan  > 0 then v_faltan  || ' ítems sin calificar' end,
             case when v_sin_obs > 0 then v_sin_obs || ' ítems en M sin observación' end))
     where id = v_pre.id
    returning * into v_pre;
  end if;

  -- Novedades: una por ítem en M (reutiliza la abierta del mismo ítem y equipo)
  for v_item in select * from _items where calificacion = 'M' order by numero loop
    update novedades
       set ultimo_preoperacional_id = v_pre.id, veces_reportada = veces_reportada + 1,
           descripcion = coalesce(v_item.observacion, descripcion)
     where equipo_id = v_pre.equipo_id and plantilla_item_id = v_item.plantilla_item_id and estado = 'abierta'
    returning * into v_nov;
    if not found then
      insert into novedades (equipo_id, plantilla_item_id, preoperacional_id, ultimo_preoperacional_id,
                             critico, descripcion, abierta_en, vence_en)
      values (v_pre.equipo_id, v_item.plantilla_item_id, v_pre.id, v_pre.id, v_item.critico,
              v_item.observacion, v_pre.capturado_en,
              case when v_item.critico then null else v_pre.capturado_en + v_plazo end);
    end if;
  end loop;

  if v_concepto <> 'APTO' then
    select string_agg(numero || '. ' || texto, ' · ' order by numero) into v_lista
      from _items where calificacion = 'M';
    insert into alertas (tipo, equipo_id, preoperacional_id, mensaje)
    values (case when v_concepto = 'NO_APTO' then 'no_apto' else 'restringido' end::tipo_alerta,
            v_pre.equipo_id, v_pre.id, v_lista);
    perform recalcular_estado_equipo(v_pre.equipo_id);
  end if;

  return jsonb_build_object('id', v_pre.id, 'concepto', v_pre.concepto,
                            'estado', v_pre.estado, 'duplicado', false);
end $function$;

CREATE OR REPLACE FUNCTION public.datos_campo()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_perfil  perfiles;
  v_asig    asignaciones;
  v_fam     familia_formato;
  v_obras   uuid[];
  v_equipos uuid[];
  v_tanquea boolean;
begin
  select * into v_perfil from perfiles where id = auth.uid() and activo;
  if not found then raise exception 'Usuario inactivo o sin perfil' using errcode = '42501'; end if;
  select * into v_asig from asignaciones where perfil_id = v_perfil.id and vigencia @> now();
  select te.familia into v_fam from equipos e join tipos_equipo te on te.codigo = e.tipo where e.id = v_asig.equipo_id;
  v_equipos := equipos_de_tanqueo(v_perfil.id, now());
  v_obras := obras_de_tanqueo(v_perfil.id, now());
  v_tanquea := v_perfil.rol = 'combustible' or exists (
    select 1 from equipos where id = any (v_equipos) and activo);

  return jsonb_build_object(
    'generado_en', now(),
    'perfil', to_jsonb(v_perfil) - 'creado_en' - 'actualizado_en',
    'asignacion', case when v_asig.id is null then null else jsonb_build_object(
        'id', v_asig.id, 'desde', v_asig.desde,
        'obra', (select jsonb_build_object('id', o.id, 'nombre', o.nombre) from obras o where o.id = v_asig.obra_id),
        'equipo', (select to_jsonb(e) - 'creado_en' - 'actualizado_en' || jsonb_build_object('familia', v_fam)
                     from equipos e where e.id = v_asig.equipo_id)) end,
    'tanquea', v_tanquea,
    -- Máquinas de sus permisos (al encargado le salen primero, junto a las de su obra).
    'equipos_tanqueo', case when v_tanquea then to_jsonb(v_equipos) end,
    -- Encargado: su obra. Con permiso: las obras donde están hoy sus máquinas.
    'obras_tanqueo', case when v_tanquea then (
        select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'nombre', o.nombre) order by o.nombre), '[]')
        from obras o
        where o.id = any (v_obras)
           or (v_perfil.rol <> 'combustible' and o.id in (
                 select u.obra_id from ubicaciones_equipo u
                  where u.equipo_id = any (v_equipos) and u.vigencia @> now()))) end,
    -- Para tanquear: equipos activos con su operador vigente (para "Entregado a").
    -- Encargado: todos; con permiso: solo sus máquinas autorizadas.
    'equipos', case when v_tanquea then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', e.id, 'codigo', e.codigo, 'tipo', e.tipo, 'clase', te.clase, 'placa', e.placa,
                 'unidad', e.unidad, 'ultima_lectura', e.ultima_lectura,
                 'operador_id', a.perfil_id, 'operador_nombre', pf.nombre,
                 'obra_id', u.obra_id) order by e.codigo), '[]')
        from equipos e
        join tipos_equipo te on te.codigo = e.tipo
        left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
        left join ubicaciones_equipo u on u.equipo_id = e.id and u.vigencia @> now()
        left join perfiles pf on pf.id = a.perfil_id
        where e.activo and (v_perfil.rol = 'combustible' or e.id = any (v_equipos))) end,
    'plantilla', case when v_fam is null or v_perfil.rol not in ('operador', 'volquetero', 'mecanico') then null else (
        select jsonb_build_object('id', pl.id, 'familia', pl.familia, 'version', pl.version,
                 'codigo_formato', pl.codigo_formato, 'titulo', pl.titulo,
                 'items', (select jsonb_agg(to_jsonb(i) - 'plantilla_id' order by i.numero)
                             from items_aplicables(pl.id, v_asig.equipo_id) i))
        from plantillas_inspeccion pl where pl.familia = v_fam and pl.activa) end,
    'materiales', case when v_perfil.rol = 'volquetero' then (
        select jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by nombre)
        from materiales where activo) end,
    -- Conductor: canteras conocidas (sugerencias; puede escribir otra)
    'canteras', case when v_perfil.rol = 'volquetero' then (
        select coalesce(jsonb_agg(nombre order by orden, nombre), '[]')
        from canteras where activo) end,
    -- Operador: actividades del control diario (MTO-PRC-003)
    'actividades', case when v_perfil.rol = 'operador' then (
        select coalesce(jsonb_agg(jsonb_build_object('id', id, 'nombre', nombre) order by orden, nombre), '[]')
        from actividades where activo) end,
    -- Encargado: los de su obra y los de máquinas sin obra fija. Todos: los de sus máquinas autorizadas.
    'solicitudes_pendientes', case when v_tanquea then (
        select coalesce(jsonb_agg(to_jsonb(s) order by s.capturado_en), '[]')
        from solicitudes_combustible s
        where s.estado = 'pendiente'
          and (s.equipo_id = any (v_equipos)
               or (v_perfil.rol = 'combustible'
                   and (s.obra_id is null or s.obra_id = any (v_obras) or s.obra_id = v_asig.obra_id)))) end,
    -- HU-33: ítems propios de H&N que llena el celular. En el control diario y
    -- el viaje ya vienen los de su máquina; en el tanqueo la app escoge según la
    -- máquina que se tanquea.
    'campos_formulario', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', c.id, 'formulario', c.formulario, 'etiqueta', c.etiqueta, 'tipo', c.tipo,
                 'opciones', c.opciones, 'obligatorio', c.obligatorio, 'tipos_equipo', c.tipos_equipo, 'equipos', c.equipos)
                 order by c.formulario, c.orden, c.creado_en), '[]')
        from campos_formulario c
        where c.activo and c.llena = 'celular'
          and (c.formulario = 'tanqueo'
            or (cardinality(c.tipos_equipo) = 0 and cardinality(c.equipos) = 0)
            or v_asig.equipo_id = any (c.equipos)
            or (select e.tipo from equipos e where e.id = v_asig.equipo_id) = any (c.tipos_equipo))
          and ((c.formulario = 'control_diario' and v_perfil.rol = 'operador')
            or (c.formulario = 'viaje' and v_perfil.rol = 'volquetero')
            or (c.formulario = 'tanqueo' and v_tanquea))),
    -- HU-37: controles diarios propios a los que les falta la firma de la obra.
    -- Van con lo guardado en el celular para poder firmarlos sin señal.
    'firmas_pendientes', case when v_perfil.rol = 'operador' then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'client_id', r.client_id, 'fecha', r.fecha, 'equipo', e.codigo, 'unidad', e.unidad, 'obra', o.nombre,
                 'lectura_inicial', r.lectura_inicial, 'lectura_final', r.lectura_final, 'trabajado', r.trabajado)
                 order by r.fecha desc, r.capturado_en desc), '[]')
        from reportes_diarios r
        join equipos e on e.id = r.equipo_id
        left join obras o on o.id = r.obra_id
        where r.operador_id = v_perfil.id and r.representante_firmado_en is null and r.estado <> 'anulado'
          and r.fecha >= fecha_local(now()) - 60) end,
    'parametros', (select jsonb_object_agg(clave, valor) from parametros)
  );
end $function$;

-- El mecánico puede tener asignada una máquina de trabajo o un vehículo.
CREATE OR REPLACE FUNCTION public.cambiar_operador(p_equipo uuid, p_perfil uuid, p_desde timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_desde  timestamptz := coalesce(p_desde, clock_timestamp());
  v_equipo equipos;
  v_perfil perfiles;
  v_actual asignaciones;
begin
  if not es_admin() then
    raise exception 'Solo la administradora asigna operadores' using errcode = '42501';
  end if;
  select * into v_equipo from equipos where id = p_equipo;
  if not found or not v_equipo.activo then
    raise exception 'La máquina no existe o está desactivada' using errcode = 'P0001';
  end if;
  if v_desde > clock_timestamp() + interval '1 minute' then
    raise exception 'La fecha no puede ser futura' using errcode = 'P0001';
  end if;
  if exists (select 1 from asignaciones where equipo_id = p_equipo and desde >= v_desde) then
    raise exception 'La máquina ya tiene un cambio de operador en esa fecha o después' using errcode = 'P0001';
  end if;
  select * into v_actual from asignaciones where equipo_id = p_equipo and vigencia @> v_desde;

  -- Sin operador
  if p_perfil is null then
    if v_actual.id is not null then
      update asignaciones set hasta = v_desde where id = v_actual.id;
    end if;
    return null;
  end if;

  select * into v_perfil from perfiles where id = p_perfil;
  if not found or not v_perfil.activo then
    raise exception 'Esa persona no existe o está desactivada' using errcode = 'P0001';
  end if;
  if v_perfil.rol not in ('operador', 'volquetero', 'mecanico') then
    raise exception '% no maneja máquinas (su rol es %)', v_perfil.nombre, v_perfil.rol using errcode = 'P0001';
  end if;
  if coalesce(es_vehiculo(p_equipo), false) and v_perfil.rol = 'operador' then
    raise exception '% es operador: los vehículos los maneja un conductor (no hace control diario)', v_perfil.nombre
      using errcode = 'P0001';
  end if;
  if not coalesce(es_vehiculo(p_equipo), false) and v_perfil.rol = 'volquetero' then
    raise exception '% es conductor: las máquinas de trabajo las maneja un operador', v_perfil.nombre
      using errcode = 'P0001';
  end if;
  if v_actual.perfil_id = p_perfil then
    return v_actual.id;  -- ya la maneja
  end if;
  if exists (select 1 from asignaciones where perfil_id = p_perfil and desde >= v_desde) then
    raise exception '% ya tiene otra asignación en esa fecha o después', v_perfil.nombre using errcode = 'P0001';
  end if;
  return asignar(p_perfil, null, p_equipo, v_desde);
end $function$;

CREATE OR REPLACE FUNCTION public.tablero_hoy(p_obra uuid DEFAULT NULL::uuid)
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

-- Si un reporte suyo no se puede enviar, la oficina también se entera.
drop policy campo_avisa on public.envios_fallidos;
create policy campo_avisa on public.envios_fallidos for insert to authenticated
  with check (mi_rol() in ('operador', 'volquetero', 'combustible', 'mecanico') and perfil_id = auth.uid());
