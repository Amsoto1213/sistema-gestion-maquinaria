-- Tanqueo a Bodega con obra (pedido de H&N, 22-dic-2026): como no hay máquina que
-- diga la obra, la escoge el encargado en el celular. Con máquina no cambia nada:
-- la obra sigue siendo la de la máquina. Sin tablas ni columnas nuevas.

-- Bodega: se respeta la obra que mandó el celular si está activa; si no la mandó
-- o ya se cerró, queda la obra del encargado, como antes.
drop trigger t10_contexto on public.tanqueos;
create trigger t10_contexto before insert on public.tanqueos
  for each row when (new.equipo_id is not null)
  execute function public.fijar_contexto_reporte('despachado_por', 'obra', 'revision');
create trigger t10_contexto_bodega before insert on public.tanqueos
  for each row when (new.equipo_id is null)
  execute function public.fijar_contexto_reporte('despachado_por', 'obra', 'revision', 'obra_libre');
comment on column public.tanqueos.equipo_id is 'Máquina tanqueada; vacío = Bodega de la obra que escogió el encargado';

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
     and not coalesce(new.obra_id = any (obras_de_tanqueo(new.despachado_por, new.capturado_en)), false)
     -- El encargado puede llevar combustible a la bodega de cualquier obra.
     and not (new.equipo_id is null and new.obra_id is not null
              and exists (select 1 from perfiles where id = new.despachado_por and rol = 'combustible')) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision,
      case when new.equipo_id is null and new.obra_id is null then 'tanqueó a bodega sin decir la obra'
           when new.equipo_id is null then 'tanqueó a bodega sin ser encargado de combustible'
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

-- El celular del encargado baja las obras activas (clave 'obras_bodega').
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
    -- Encargado: obras activas, para decir a cuál va el combustible de Bodega.
    'obras_bodega', case when v_perfil.rol = 'combustible' then (
        select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'nombre', o.nombre) order by o.nombre), '[]')
        from obras o where o.activa) end,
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
