-- =============================================================================
-- HU-37 (S8): el control diario lo firman el operario y el representante de la
-- obra, no la administradora (decisión del 22-dic-2026; reemplaza la del 16-dic)
--
-- Las dos firmas son imágenes del celular (adjuntos del reporte, categoría
-- 'firma'): orden 1 la del operario, orden 2 la del representante. Aquí se guarda
-- quién firmó por la obra y cuándo.
--
-- firmado_por / firmado_en / firma_id (la firma de la administradora) se quedan
-- como historial: ya no cuentan como firma del control diario.
-- =============================================================================

alter table public.reportes_diarios
  add column representante_nombre     text check (length(representante_nombre) <= 120),
  add column representante_cedula     text check (length(representante_cedula) <= 30),
  add column representante_firmado_en timestamptz,
  add constraint rd_representante_ck check ((representante_nombre is null) = (representante_firmado_en is null));

comment on column public.reportes_diarios.firmado_en is 'Historial: firma de la administradora hasta la HU-37. La que vale es la del representante de la obra.';

drop index public.rd_pendiente_firma_idx;
create index rd_pendiente_firma_idx on public.reportes_diarios (operador_id, fecha)
  where representante_firmado_en is null and estado <> 'anulado';

-- Una fila cada vez que el representante firma después uno o varios días.
-- Guarda los client_id: si un control llega más tarde que su firma, el trigger
-- t26_firma_obra se la pone al entrar.
create table public.firmas_obra (
  client_id   uuid primary key,
  operador_id uuid not null references public.perfiles (id),
  nombre      text not null,
  cedula      text,
  firmado_en  timestamptz not null,
  reportes    uuid[] not null,          -- client_id de los controles diarios
  recibido_en timestamptz not null default now()
);
create index fo_reportes_idx on public.firmas_obra using gin (reportes);

alter table public.firmas_obra enable row level security;
revoke all on public.firmas_obra from anon, authenticated;
grant select on public.firmas_obra to authenticated;
create policy ver_propio_o_admin on public.firmas_obra for select to authenticated
  using (operador_id = auth.uid() or public.es_admin());

-- Un dato raro en la firma nunca rechaza el reporte (regla 3): se acomoda.
create function public.fijar_firma_obra()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v firmas_obra;
begin
  if new.representante_firmado_en is null then
    select * into v from firmas_obra
     where reportes @> array[new.client_id] and operador_id = new.operador_id
     order by firmado_en limit 1;
    new.representante_nombre     := v.nombre;
    new.representante_cedula     := v.cedula;
    new.representante_firmado_en := v.firmado_en;
  else
    new.representante_nombre := coalesce(nullif(left(trim(new.representante_nombre), 120), ''), 'Sin nombre');
    new.representante_cedula := nullif(left(trim(new.representante_cedula), 30), '');
    new.representante_firmado_en := least(new.representante_firmado_en, now());
  end if;
  return new;
end $$;

create trigger t26_firma_obra before insert on public.reportes_diarios
  for each row execute function public.fijar_firma_obra();

-- El celular la llama desde su cola: p = client_id, nombre, cedula, firmado_en y
-- reportes (client_id de los controles). Repetirla no cambia nada, y nunca
-- reemplaza una firma que ya estaba ni toca controles de otra persona.
create function public.firmar_por_obra(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v firmas_obra;
  v_n int;
begin
  if not exists (select 1 from perfiles where id = auth.uid() and activo) then
    raise exception 'Usuario inactivo o sin perfil' using errcode = '42501';
  end if;
  insert into firmas_obra (client_id, operador_id, nombre, cedula, firmado_en, reportes)
  values ((p ->> 'client_id')::uuid, auth.uid(),
          coalesce(nullif(left(trim(p ->> 'nombre'), 120), ''), 'Sin nombre'),
          nullif(left(trim(p ->> 'cedula'), 30), ''),
          least(coalesce((p ->> 'firmado_en')::timestamptz, now()), now()),
          array(select x::uuid from jsonb_array_elements_text(p -> 'reportes') x))
  on conflict (client_id) do nothing
  returning * into v;
  if not found then return jsonb_build_object('duplicado', true); end if;

  perform set_config('app.motivo', 'Firma del representante de la obra', true);
  update reportes_diarios
     set representante_nombre = v.nombre, representante_cedula = v.cedula, representante_firmado_en = v.firmado_en
   where client_id = any (v.reportes) and operador_id = v.operador_id
     and representante_firmado_en is null and estado <> 'anulado';
  get diagnostics v_n = row_count;
  perform set_config('app.motivo', '', true);
  return jsonb_build_object('duplicado', false, 'firmados', v_n);
end $$;

grant execute on function public.firmar_por_obra(jsonb) to authenticated;

-- El aviso de una firma que no se pudo enviar se quita cuando la firma llega.
create or replace view public.envios_sin_resolver with (security_invoker = true) as
select ef.client_id, ef.tipo, ef.error, ef.intentos, ef.detenido, ef.datos,
       ef.capturado_en, ef.primer_aviso_en, ef.ultimo_aviso_en,
       ef.perfil_id, p.nombre as operador_nombre, p.usuario as operador_usuario,
       ef.equipo_id, e.codigo as equipo_codigo,
       ef.obra_id, o.nombre as obra_nombre
  from public.envios_fallidos ef
  join public.perfiles p on p.id = ef.perfil_id
  left join public.equipos e on e.id = ef.equipo_id
  left join public.obras o on o.id = ef.obra_id
 where not exists (select 1 from public.reportes_diarios r where r.client_id = ef.client_id)
   and not exists (select 1 from public.preoperacionales r where r.client_id = ef.client_id)
   and not exists (select 1 from public.tanqueos r where r.client_id = ef.client_id)
   and not exists (select 1 from public.viajes_material r where r.client_id = ef.client_id)
   and not exists (select 1 from public.solicitudes_combustible r where r.client_id = ef.client_id)
   and not exists (select 1 from public.firmas_obra r where r.client_id = ef.client_id);

-- Igual que en 20261219120300, con la firma del representante.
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

-- Igual que en 20261219121000, con la firma del representante.
CREATE OR REPLACE FUNCTION public.resumen_r6_disciplina_vobo(p_desde date, p_hasta date, p_dia_inicio integer)
 RETURNS TABLE(obra text, controles integer, controles_sin_firma integer, firmados_tarde integer, preoperacionales integer, sin_vobo integer, vobo_tarde integer, hay_atraso boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with plazo as (select coalesce((param('plazo_firma_dias') #>> '{}')::int, 2) as dias),
  rd as (
    select r.obra_id, count(*)::int n,
           count(*) filter (where r.representante_firmado_en is null)::int sin,
           count(*) filter (where r.representante_firmado_en is not null and fecha_local(r.representante_firmado_en) > r.fecha + (select dias from plazo))::int tarde
      from reportes_diarios r
     where r.fecha between p_desde and p_hasta and r.estado <> 'anulado'
     group by r.obra_id),
  po as (
    select p.obra_id, count(*)::int n,
           count(*) filter (where p.vobo_en is null)::int sin,
           count(*) filter (where p.vobo_en is not null and fecha_local(p.vobo_en) > p.fecha + (select dias from plazo))::int tarde
      from preoperacionales p
     where p.fecha between p_desde and p_hasta and p.estado <> 'anulado'
     group by p.obra_id)
  select coalesce(o.nombre, 'Sin obra'),
         coalesce(rd.n, 0), coalesce(rd.sin, 0), coalesce(rd.tarde, 0),
         coalesce(po.n, 0), coalesce(po.sin, 0), coalesce(po.tarde, 0),
         coalesce(rd.sin, 0) + coalesce(rd.tarde, 0) + coalesce(po.sin, 0) + coalesce(po.tarde, 0) > 0
    from rd full join po on po.obra_id = rd.obra_id
    left join obras o on o.id = coalesce(rd.obra_id, po.obra_id)
   order by coalesce(rd.sin, 0) + coalesce(po.sin, 0) desc, 1
$function$;

-- Igual que en 20261222170000, más los controles sin firma de la obra.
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
    'plantilla', case when v_fam is null or v_perfil.rol not in ('operador', 'volquetero') then null else (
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
