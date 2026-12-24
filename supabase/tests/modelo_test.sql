-- =============================================================================
-- Pruebas del modelo: reglas del servidor y RLS por rol.
-- Corre sobre una base con migraciones + seed:   psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/modelo_test.sql
-- Todo ocurre en una transacción que se revierte: no deja datos.
-- Pensada para una base recién reseteada (db reset) con solo el seed: asume UNA obra y 25 equipos
-- sin asignaciones. En dev con datos del importador (2 obras, 19 asignaciones) no corre; para eso está el CI.
-- =============================================================================
\set QUIET on
\pset tuples_only on
\o /dev/null
begin;
-- "Hoy" es el de Colombia, como en fecha_local(): con la hora UTC, de 7 p. m. a
-- medianoche current_date ya es mañana y las pruebas de fechas fallan.
set local time zone 'America/Bogota';

create function public._afirmar(p_ok boolean, p_msg text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception 'FALLÓ: %', p_msg; end if;
  raise notice 'ok  %', p_msg;
end $$;
grant execute on function public._afirmar(boolean, text) to authenticated, anon;

-- Escenario ----------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@hyn.local'),
  ('00000000-0000-0000-0000-000000000001', 'op1@hyn.local'),
  ('00000000-0000-0000-0000-000000000002', 'op2@hyn.local'),
  ('00000000-0000-0000-0000-0000000000c0', 'comb@hyn.local'),
  ('00000000-0000-0000-0000-0000000000b0', 'volq@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol, licencia_numero) values
  ('00000000-0000-0000-0000-00000000000a', 'admin', 'Administradora', 'admin', null),
  ('00000000-0000-0000-0000-000000000001', 'op1', 'Fredy', 'operador', 'LIC-1'),
  ('00000000-0000-0000-0000-000000000002', 'op2', 'Javier Sarmiento', 'operador', 'LIC-2'),
  ('00000000-0000-0000-0000-0000000000c0', 'comb', 'Encargado', 'combustible', null),
  ('00000000-0000-0000-0000-0000000000b0', 'volq', 'Baldomero Torres', 'volquetero', 'LIC-3');
update public.equipos set lectura_base = 1000 where codigo = 'EXC-01';
-- Las reglas base del control diario se prueban sin exigir el preoperacional; la exigencia
-- (activa desde la migración de S3) tiene su propia prueba en la sección 10.
update public.parametros set valor = 'false'::jsonb where clave = 'exigir_preoperacional';

-- Atajos: actuar como un usuario
create function public._como(p_usuario text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub',
    case p_usuario when 'admin' then '00000000-0000-0000-0000-00000000000a'
                   when 'op1'   then '00000000-0000-0000-0000-000000000001'
                   when 'op2'   then '00000000-0000-0000-0000-000000000002'
                   when 'comb'  then '00000000-0000-0000-0000-0000000000c0'
                   when 'volq'  then '00000000-0000-0000-0000-0000000000b0' end, true);
end $$;
create function public._eq(p_codigo text) returns uuid language sql stable security definer as $$
  select id from public.equipos where codigo = p_codigo
$$;
-- Payload de preoperacional: todo B salvo los números en p_malos (con observación)
create function public._preop(p_equipo text, p_malos int[], p_hace interval default '0',
                              p_lectura numeric default null, p_limite int default null)
returns jsonb language sql stable security definer as $$
  select jsonb_build_object(
    'client_id', gen_random_uuid(), 'equipo_id', public._eq(p_equipo), 'plantilla_id', pl.id,
    'capturado_en', now() - p_hace, 'lectura_inicial', p_lectura,
    'items', (select jsonb_agg(jsonb_build_object(
                'client_id', gen_random_uuid(), 'plantilla_item_id', i.id,
                'calificacion', case when i.numero = any (p_malos) then 'M' else 'B' end,
                'observacion', case when i.numero = any (p_malos) then 'Falla de prueba' end))
              from (select * from public.items_aplicables(pl.id, public._eq(p_equipo))
                    order by numero limit p_limite) i))
  from public.plantillas_inspeccion pl
  join public.tipos_equipo te on te.familia = pl.familia and pl.activa
  join public.equipos e on e.tipo = te.codigo and e.codigo = p_equipo
$$;
grant execute on function public._como(text), public._eq(text),
  public._preop(text, int[], interval, numeric, int) to authenticated, anon;

-- 1. Asignaciones (administradora) ---------------------------------------------------
select public._como('admin');
set local role authenticated;
select public.asignar('00000000-0000-0000-0000-000000000001', o.id, public._eq('EXC-01'), now() - interval '5 days'),
       public.asignar('00000000-0000-0000-0000-000000000002', o.id, public._eq('EXC-02'), now() - interval '5 days'),
       public.asignar('00000000-0000-0000-0000-0000000000c0', o.id, null,                now() - interval '5 days'),
       public.asignar('00000000-0000-0000-0000-0000000000b0', o.id, public._eq('VOL-01'), now() - interval '5 days')
from public.obras o;
select public._afirmar((select count(*) from public.asignaciones where hasta is null) = 4, 'cuatro asignaciones vigentes');
do $$ begin
  insert into public.asignaciones (perfil_id, obra_id, equipo_id, desde)
  select '00000000-0000-0000-0000-000000000002', o.id, public._eq('EXC-01'), now() - interval '1 day' from public.obras o;
  raise exception 'FALLÓ: permitió dos asignaciones del mismo equipo a la vez';
exception when exclusion_violation then raise notice 'ok  el equipo no admite dos asignaciones a la vez';
end $$;
do $$ begin
  insert into public.asignaciones (perfil_id, obra_id) select '00000000-0000-0000-0000-000000000001', id from public.obras;
  raise exception 'FALLÓ: operador sin equipo';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  un operador no se asigna sin equipo';
end $$;
select public._afirmar(public.siguiente_codigo('ran') = 'RAN-01', 'siguiente código de menor: RAN-01');

-- 2. Datos para trabajar sin señal (operador) ---------------------------------------------
select public._como('op1');
select public._afirmar((public.datos_campo() -> 'asignacion' -> 'equipo' ->> 'codigo') = 'EXC-01', 'datos_campo trae su equipo');
select public._afirmar(jsonb_array_length(public.datos_campo() -> 'plantilla' -> 'items') = 46,
  'plantilla EX para excavadora: 46 ítems (oculta el de miniexcavadora)');

-- 3. Preoperacional NO APTO: crítico en M ---------------------------------------------------
-- Manda EXC-02 a propósito: el servidor usa el equipo de su asignación (EXC-01).
create temp table _r as select public.enviar_preoperacional(
  public._preop('EXC-01', array[1, 8]) || jsonb_build_object('equipo_id', public._eq('EXC-02'), 'lectura_inicial', 1000)) r;
select public._afirmar((select r ->> 'concepto' from _r) = 'NO_APTO', 'ítem crítico en M → NO APTO');
select public._afirmar((select equipo_id from public.preoperacionales where id = (select (r ->> 'id')::uuid from _r)) = public._eq('EXC-01'),
  'el servidor fija el equipo de la asignación, no el que manda el celular');
select public._afirmar((select estado from public.preoperacionales where id = (select (r ->> 'id')::uuid from _r)) = 'enviado',
  'preoperacional completo y con lectura esperada queda enviado');
reset role;
select public._afirmar((select estado from public.equipos where codigo = 'EXC-01') = 'no_apto', 'el equipo pasa a No apto');
select public._afirmar((select count(*) from public.novedades where equipo_id = public._eq('EXC-01')) = 2, 'dos novedades abiertas (ítems 1 y 8)');
select public._afirmar((select count(*) from public.alertas where tipo = 'no_apto') = 1, 'una alerta No apto');
select public._afirmar((select vence_en is null from public.novedades n join public.plantilla_items pi on pi.id = n.plantilla_item_id
                        where n.equipo_id = public._eq('EXC-01') and pi.numero = 1), 'la novedad crítica no vence: bloquea');

-- Reenvío idéntico (cola sin señal): no duplica nada
select public._como('op1');
set local role authenticated;
select public._afirmar((public.enviar_preoperacional(public._preop('EXC-01', array[1])
                         || jsonb_build_object('client_id', (select client_id from public.preoperacionales limit 1))) ->> 'duplicado')::boolean,
  'reenviar el mismo client_id devuelve el existente');
reset role;
select public._afirmar((select count(*) from public.preoperacionales) = 1 and (select count(*) from public.alertas) = 1,
  'el reenvío no crea otro preoperacional ni otra alerta');

-- 4. Control diario: lectura inicial del servidor y reportes a revisar -------------------------
select public._como('op1');
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, lectura_final, capturado_en)
values (gen_random_uuid(), '00000000-0000-0000-0000-000000000002', public._eq('EXC-02'), 1008, now() - interval '2 days'),
       (gen_random_uuid(), '00000000-0000-0000-0000-000000000001', public._eq('EXC-01'), 1040, now() - interval '1 day');
select public._afirmar((select lectura_inicial = 1000 and trabajado = 8 and estado = 'enviado' and operador_id = auth.uid()
                        and equipo_id = public._eq('EXC-01')
                        from public.reportes_diarios where fecha = public.fecha_local(now() - interval '2 days')),
  'inicial = lectura base; persona y equipo los fija el servidor');
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%más de 24 h%'
                        from public.reportes_diarios where fecha = public.fecha_local(now() - interval '1 day')),
  '32 h en un día → a revisar (no se rechaza)');
insert into public.reportes_diarios (client_id, operador_id, equipo_id, lectura_final, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('EXC-01'), 1045, now());
select public._afirmar((select lectura_inicial = 1040 and preoperacional_id is not null and estado = 'a_revisar'
                        and motivo_revision like '%No apto%'
                        from public.reportes_diarios where fecha = public.fecha_local(now())),
  'hoy: enlaza el preoperacional No apto y exige novedad varado/mantenimiento');
-- Reenvío del mismo client_id con upsert: no duplica
insert into public.reportes_diarios (client_id, operador_id, equipo_id, lectura_final, capturado_en)
select client_id, operador_id, equipo_id, lectura_final, capturado_en from public.reportes_diarios
 where fecha = public.fecha_local(now())
on conflict (client_id) do nothing;
select public._afirmar((select count(*) from public.reportes_diarios) = 3, 'on conflict (client_id) do nothing: sin duplicados');
reset role;
select public._afirmar((select ultima_lectura from public.equipos where codigo = 'EXC-01') = 1045, 'caché de última lectura actualizada');

-- 5. RLS: otro operador no ve ni toca lo ajeno ---------------------------------------------------
select public._como('op2');
set local role authenticated;
select public._afirmar((select count(*) from public.reportes_diarios) = 0, 'op2 no ve los controles de op1');
select public._afirmar((select count(*) from public.perfiles) = 1, 'op2 solo ve su propio perfil (el panel lista personas)');
select public._afirmar((select count(*) from public.preoperacionales) = 0, 'op2 no ve los preoperacionales de op1');
select public._afirmar((select count(*) from public.novedades) = 0, 'el campo no ve novedades');
select public._afirmar((select count(*) from public.equipos) = 25, 'el campo sí lee el catálogo de equipos');
with u as (update public.equipos set estado_manual = 'fuera_servicio' returning 1)
select public._afirmar((select count(*) from u) = 0, 'el campo no puede modificar equipos');
do $$ begin
  insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, combustible, galones, capturado_en)
  values (gen_random_uuid(), auth.uid(), public._eq('EXC-02'), current_date, 'ACPM', 10, now());
  raise exception 'FALLÓ: un operador registró un tanqueo';
exception when insufficient_privilege then raise notice 'ok  un operador no puede registrar tanqueos';
end $$;
do $$ begin
  perform public.marcar_novedades_vencidas();
  raise exception 'FALLÓ: el campo ejecutó una función interna';
exception when insufficient_privilege then raise notice 'ok  funciones internas sin permiso de ejecución';
end $$;

-- 6. Solicitud de combustible y tanqueo ------------------------------------------------------------
select public._como('volq');
insert into public.solicitudes_combustible (client_id, solicitante_id, equipo_id, nota, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), 'Casi en reserva', now() - interval '1 hour');
select public._como('comb');
select public._afirmar((select count(*) from public.solicitudes_combustible where estado = 'pendiente') = 1,
  'el encargado ve la solicitud pendiente de su obra');
select public._afirmar(jsonb_array_length(public.datos_campo() -> 'equipos') = 25, 'datos_campo del encargado: los 25 equipos');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, valor_cop, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), current_date, 152340, 'ACPM', 35.5, 560000, now()),
       (gen_random_uuid(), auth.uid(), public._eq('EXC-02'),  current_date, null,   'ACPM', 20.0, 316000, now());
select public._afirmar((select count(*) from public.solicitudes_combustible where estado = 'atendida') = 1,
  'el tanqueo cierra la solicitud del equipo');
select public._afirmar((select estado = 'a_revisar' from public.tanqueos where equipo_id = public._eq('EXC-02')),
  'equipo mayor sin horómetro → a revisar');

-- 6b. La obra es la de la máquina (migración obra_del_equipo) -------------------------------------
reset role;
insert into public.obras (nombre) values ('Segunda obra');
select public._afirmar((select count(*) from public.ubicaciones_equipo where hasta is null) = 3,
  'asignar operador a máquina ubica la máquina en la obra (EXC-01, EXC-02, VOL-01)');
select public._afirmar(public.obra_del_equipo(public._eq('VOL-01')) = (select id from public.obras where nombre like 'Obra piloto%'),
  'la volqueta está en la obra piloto');
select public._como('volq');
set local role authenticated;
select public._afirmar(public.datos_campo() -> 'obras' is null, 'datos_campo del conductor ya no trae obras para elegir');
insert into public.viajes_material (client_id, conductor_id, equipo_id, obra_id, fecha, material_id, m3, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), (select id from public.obras where nombre = 'Segunda obra'),
        current_date, 1, 12, now()),
       (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), null, current_date, 1, 12, now());
select public._afirmar((select count(*) from public.viajes_material v join public.obras o on o.id = v.obra_id
                        where o.nombre like 'Obra piloto%') = 2, 'el viaje toma la obra de la volqueta aunque el celular mande otra');
do $$ begin
  perform public.ubicar_equipo(public._eq('VOL-01'), (select id from public.obras where nombre = 'Segunda obra'));
  raise exception 'FALLÓ: el conductor movió la máquina';
exception when insufficient_privilege then raise notice 'ok  solo la administradora mueve máquinas de obra';
end $$;
-- La administradora mueve la volqueta: su conductor sigue con ella, en la obra nueva.
select public._como('admin');
select public.ubicar_equipo(public._eq('VOL-01'), (select id from public.obras where nombre = 'Segunda obra'),
                            now() - interval '30 minutes');
select public._afirmar((select o.nombre from public.asignaciones a join public.obras o on o.id = a.obra_id
                         where a.perfil_id = '00000000-0000-0000-0000-0000000000b0' and a.hasta is null) = 'Segunda obra',
  'al mover la máquina, la asignación vigente de su conductor pasa a la obra nueva');
select public._afirmar((select count(*) from public.asignaciones
                         where perfil_id = '00000000-0000-0000-0000-0000000000b0') = 2,
  'y la asignación anterior queda cerrada (historia)');
select public._como('volq');
insert into public.viajes_material (client_id, conductor_id, equipo_id, fecha, material_id, m3, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), current_date, 1, 10, now() - interval '2 hours'),
       (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), current_date, 1, 10, now());
select public._afirmar((select count(*) from public.viajes_material v join public.obras o on o.id = v.obra_id
                         where v.m3 = 10 and o.nombre = 'Segunda obra') = 1,
  'un viaje hecho antes del traslado conserva la obra de ese momento');
-- El pedido de la volqueta (ya en la Segunda obra) no le llega al encargado de la obra piloto.
insert into public.solicitudes_combustible (client_id, solicitante_id, equipo_id, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), now());
select public._como('comb');
select public._afirmar((select count(*) from public.solicitudes_combustible where estado = 'pendiente') = 0,
  'el encargado no ve pedidos de máquinas de otra obra');
select public._afirmar(jsonb_array_length(public.datos_campo() -> 'solicitudes_pendientes') = 0,
  'ni en datos_campo');
-- Tanqueo: obra de la máquina tanqueada, no la del encargado.
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, capturado_en)
values (gen_random_uuid(), auth.uid(), public._eq('VOL-01'), current_date, 152400, 'ACPM', 10, now());
select public._afirmar((select o.nombre from public.tanqueos t join public.obras o on o.id = t.obra_id
                         where t.galones = 10) = 'Segunda obra', 'el tanqueo toma la obra de la máquina');
-- 7. Preoperacional RESTR., incompleto y duplicado ----------------------------------------------------
select public._como('op2');
create temp table _r2 as select public.enviar_preoperacional(public._preop('EXC-02', array[8])) r;
select public._afirmar((select r ->> 'concepto' from _r2) = 'RESTR', 'solo no críticos en M → RESTR.');
select public._como('volq');
select public._afirmar((public.enviar_preoperacional(public._preop('VOL-01', '{}', p_limite => 10)) ->> 'estado') = 'a_revisar',
  'preoperacional con ítems sin calificar → a revisar');
select public._afirmar((public.enviar_preoperacional(public._preop('VOL-01', '{}')) ->> 'estado') = 'a_revisar',
  'segundo preoperacional del mismo equipo en el día → a revisar');
reset role;
select public._afirmar((select estado from public.equipos where codigo = 'EXC-02') = 'restringido', 'el equipo queda Restringido');
select public._afirmar((select vence_en - abierta_en from public.novedades where equipo_id = public._eq('EXC-02')) = interval '72 hours',
  'la novedad no crítica vence a las 72 h');
update public.novedades set vence_en = now() - interval '1 minute' where equipo_id = public._eq('EXC-02');
select public._afirmar(public.marcar_novedades_vencidas() = 1, 'el job alerta la novedad vencida');
select public._afirmar(public.marcar_novedades_vencidas() = 0, 'y no la vuelve a alertar');

-- 8. Acciones de la administradora --------------------------------------------------------------------
select public._como('admin');
set local role authenticated;
-- Panel (HU-21): la administradora no tiene asignación y aun así ve todo, con
-- equipo, obra y operador (lo que el panel pide en una sola consulta).
select public._afirmar(not exists (select 1 from public.asignaciones a where a.perfil_id = auth.uid()),
  'la administradora no tiene asignación');
select public._afirmar((select count(*) from public.reportes_diarios r
                          join public.equipos e on e.id = r.equipo_id
                          join public.obras o on o.id = r.obra_id
                          join public.perfiles p on p.id = r.operador_id) = 3,
  'panel: la administradora ve los 3 controles con equipo, obra y operador');
select public._afirmar((select count(*) from public.reportes_diarios
                         where operador_id = (select id from public.perfiles where usuario = 'op1')
                           and fecha between public.fecha_local(now() - interval '2 days') and public.fecha_local(now())) = 3,
  'panel: filtro por persona y rango de fechas');
select public._afirmar((select count(*) from public.perfiles where rol <> 'admin') >= 4,
  'panel: la administradora lista a las personas de campo');
select public._afirmar(public.dar_vobo_preoperacionales(array(select id from public.preoperacionales), now() - interval '30 minutes') = 1,
  'Vo.Bo. sin firma guardada: de todos los preoperacionales, solo toma el Restringido');
select public._afirmar((select bool_and((vobo_en is not null) = (concepto = 'RESTR')) from public.preoperacionales)
                   and (select bool_and(vobo_por = auth.uid() and vobo_firma_id is null and autorizado_en < vobo_en)
                          from public.preoperacionales where concepto = 'RESTR'),
  'el Vo.Bo. guarda quién, cuándo y la hora de la autorización telefónica');
insert into public.firmas default values;
insert into public.firmas default values;
select public._afirmar((select count(*) from public.firmas where vigente) = 1, 'una sola firma vigente por persona');
select public._afirmar(public.firmar_reportes_diarios(array(select id from public.reportes_diarios)) = 3, 'firma en lote de controles diarios');
select public.cerrar_novedad(id, 'OT-001', 'Mecánico de prueba') from public.novedades where equipo_id = public._eq('EXC-01');
select public._afirmar((select estado from public.equipos where codigo = 'EXC-01') = 'operativo', 'cerrar la última novedad libera el equipo');
select public._afirmar((select bool_and(liberado_en is not null and liberado_por = auth.uid()) from public.preoperacionales
                         where equipo_id = public._eq('EXC-01') and concepto = 'NO_APTO'),
  'cerrar la última novedad crítica deja el NO APTO marcado como liberado');
update public.equipos set estado_manual = 'mantenimiento' where codigo = 'EXC-02';
select public._afirmar((select estado from public.equipos where codigo = 'EXC-02') = 'mantenimiento',
  'estado manual de mayor prioridad gana sobre Restringido');
select public.corregir_reporte('reportes_diarios', id, '{"lectura_final": 1030, "estado": "enviado"}', 'Error de digitación confirmado por teléfono')
  from public.reportes_diarios where fecha = public.fecha_local(now() - interval '1 day');
select public._afirmar((select motivo = 'Error de digitación confirmado por teléfono' and antes ->> 'lectura_final' = '1040.0'
                        and despues ->> 'lectura_final' = '1030.0' and hecho_por = auth.uid()
                        from public.auditoria where tabla = 'reportes_diarios' and motivo is not null and antes ? 'lectura_final'),
  'la corrección queda auditada con valor anterior, nuevo y motivo');
do $$ begin
  perform public.corregir_reporte('reportes_diarios', (select id from public.reportes_diarios limit 1), '{"operador_id": null}', 'x');
  raise exception 'FALLÓ: corrigió una columna no editable';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  no se corrigen columnas protegidas';
end $$;

select public._afirmar((select c.hecho_por <> 'El sistema' and c.motivo = 'Error de digitación confirmado por teléfono'
                               and c.cambios -> 'lectura_final' ->> 'antes' = '1040.0' and c.cambios -> 'lectura_final' ->> 'despues' = '1030.0'
                          from public.reportes_diarios r,
                               lateral public.cambios_reporte('reportes_diarios', r.id) c
                         where r.fecha = public.fecha_local(now() - interval '1 day') and c.motivo is not null
                         limit 1),
  'HU-23: cambios_reporte muestra quién, el motivo y cada campo con antes y después');
do $$ begin
  perform public.cambios_reporte('auditoria', gen_random_uuid());
  raise exception 'FALLÓ: cambios_reporte aceptó otra tabla';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  cambios_reporte solo lee reportes';
end $$;
reset role;
select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.cambios_reporte('reportes_diarios', gen_random_uuid());
  raise exception 'FALLÓ: un operador vio los cambios';
exception when insufficient_privilege then raise notice 'ok  un operador no ve los cambios de los reportes';
end $$;
reset role;
select public._como('admin');
set local role authenticated;

-- 9. Utilidades y anónimos -------------------------------------------------------------------------
select public._afirmar(public.inicio_semana('2026-10-15', 1) = '2026-10-12', 'semana calendario: jueves 15 → lunes 12');
select public._afirmar(public.inicio_semana('2026-10-15', 4) = '2026-10-15', 'corte jueves: jueves 15 → jueves 15');
select public._afirmar(public.inicio_semana('2026-10-14', 4) = '2026-10-08', 'corte jueves: miércoles 14 → jueves 8');
reset role;
set local role anon;
do $$ begin
  perform 1 from public.equipos;
  raise exception 'FALLÓ: anónimo leyó equipos';
exception when insufficient_privilege then raise notice 'ok  sin sesión no se lee nada';
end $$;

reset role;
-- 10. HU-11: el tope de 24 h solo aplica a equipos en horas; el operador relee su reporte --------
-- VOL-01 va en km: 100 km en un día es normal y no se manda a revisar.
-- Sesión de servicio (sin auth.uid()): el trigger respeta lo enviado y no agrega motivos ajenos.
select set_config('request.jwt.claim.sub', '', true);
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values (gen_random_uuid(), '00000000-0000-0000-0000-000000000002', public._eq('VOL-01'),
        current_date - 4, 500, now() - interval '4 days'),
       (gen_random_uuid(), '00000000-0000-0000-0000-000000000002', public._eq('VOL-01'),
        current_date - 3, 600, now() - interval '3 days');
select public._afirmar((select estado = 'enviado' and lectura_inicial = 500 and trabajado = 100
                        from public.reportes_diarios
                        where equipo_id = public._eq('VOL-01') and fecha = current_date - 3),
  'en km no hay tope de 24: 100 km en un día queda enviado');
delete from public.reportes_diarios where equipo_id = public._eq('VOL-01');
update public.equipos set ultima_lectura = null, ultima_lectura_en = null where codigo = 'VOL-01';

-- HU-08: con exigir_preoperacional = true, un control diario sin preoperacional del día va a revisar
-- (nunca se rechaza, regla 3).
update public.parametros set valor = 'true'::jsonb where clave = 'exigir_preoperacional';
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values (gen_random_uuid(), '00000000-0000-0000-0000-000000000002', public._eq('VOL-01'),
        current_date - 4, 500, now() - interval '4 days');
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%sin preoperacional del día%'
                        from public.reportes_diarios where equipo_id = public._eq('VOL-01')),
  'con exigir_preoperacional, control diario sin preoperacional del día → a revisar');
delete from public.reportes_diarios where equipo_id = public._eq('VOL-01');
update public.equipos set ultima_lectura = null, ultima_lectura_en = null where codigo = 'VOL-01';
update public.parametros set valor = 'false'::jsonb where clave = 'exigir_preoperacional';

-- La app consulta su reporte de hoy por fecha: RLS le deja ver el suyo y solo el suyo.
select public._como('op1');
set local role authenticated;
select public._afirmar((select count(*) from public.reportes_diarios
                        where fecha = public.fecha_local(now())) = 1,
  'el operador relee su reporte de hoy filtrando por fecha');
select public._como('op2');
select public._afirmar((select count(*) from public.reportes_diarios
                        where fecha = public.fecha_local(now())) = 0,
  'y otro operador no ve el de hoy de op1');
reset role;

-- 11. Avisos de envíos fallidos: el celular avisa lo que el servidor rechazó ------------------
select public._como('op1');
set local role authenticated;
-- Manda perfil_id ajeno a propósito: el servidor lo corrige (regla 2).
insert into public.envios_fallidos (client_id, tipo, perfil_id, error, intentos, datos, capturado_en)
values ('00000000-0000-0000-0000-0000000000f1', 'reporte_diario', '00000000-0000-0000-0000-000000000002',
        'P0001: rechazo de prueba', 1, '{"lectura_final": 1234, "observaciones": "PRUEBA"}', now());
select public._afirmar((select perfil_id = '00000000-0000-0000-0000-000000000001'
                               and equipo_id is not distinct from (
                                 select a.equipo_id from public.asignaciones a
                                  where a.perfil_id = '00000000-0000-0000-0000-000000000001'
                                    and a.vigencia @> now() limit 1)
                        from public.envios_fallidos where client_id = '00000000-0000-0000-0000-0000000000f1'),
  'aviso de envío fallido: persona y equipo los fija el servidor');
-- Cada rechazo actualiza la misma fila (upsert por client_id), como hace el celular.
insert into public.envios_fallidos (client_id, tipo, error, intentos, detenido, datos, capturado_en)
values ('00000000-0000-0000-0000-0000000000f1', 'reporte_diario', 'P0001: rechazo de prueba', 5, true, '{}', now())
on conflict (client_id) do update set intentos = excluded.intentos, detenido = excluded.detenido, error = excluded.error;
select public._afirmar((select count(*) = 1 and bool_and(intentos = 5 and detenido)
                        from public.envios_fallidos where client_id = '00000000-0000-0000-0000-0000000000f1'),
  'el aviso se actualiza en la misma fila: intento 5, detenido');

select public._como('op2');
select public._afirmar((select count(*) from public.envios_sin_resolver) = 0,
  'otro operador no ve avisos ajenos');
update public.envios_fallidos set error = 'x' where client_id = '00000000-0000-0000-0000-0000000000f1';
reset role;
select public._afirmar((select error <> 'x' from public.envios_fallidos
                        where client_id = '00000000-0000-0000-0000-0000000000f1'),
  'ni los modifica');

select public._como('admin');
set local role authenticated;
select public._afirmar((select count(*) = 1 and bool_and(operador_nombre = 'Fredy' and detenido)
                        from public.envios_sin_resolver),
  'la administradora ve el aviso sin resolver con el nombre del operador');
do $$ begin
  insert into public.envios_fallidos (client_id, tipo, error, intentos, capturado_en)
  values (gen_random_uuid(), 'reporte_diario', 'x', 1, now());
  raise exception 'FALLÓ: la administradora creó un aviso de campo';
exception when insufficient_privilege then raise notice 'ok  la administradora no crea avisos de campo';
end $$;
reset role;

-- Cuando el reporte por fin llega, el aviso sale solo de la vista.
select set_config('request.jwt.claim.sub', '', true);
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-000000000001', public._eq('VOL-01'),
        current_date - 10, 700, now() - interval '10 days');
select public._como('admin');
set local role authenticated;
select public._afirmar((select count(*) from public.envios_sin_resolver) = 0,
  'al llegar el reporte, el aviso se resuelve solo');
reset role;
set local role anon;
do $$ begin
  perform 1 from public.envios_sin_resolver;
  raise exception 'FALLÓ: anónimo leyó avisos';
exception when insufficient_privilege then raise notice 'ok  sin sesión no se leen avisos';
end $$;
reset role;

-- 12. Flota y materiales de H&N (dic-2026) ---------------------------------------------
select public._afirmar((select count(*) from public.equipos where codigo ~ '^EXC-0[1-4]$') = 4,
  'excavadoras con código de dos dígitos (EXC-01…EXC-04)');
select public._afirmar((select serie from public.equipos where placa = 'QJZ862') = '1FVHG3DV2RHVD7649',
  'QJZ862 lleva el chasis de su póliza');
select public._como('volq');
set local role authenticated;
select public._afirmar(public.datos_campo() -> 'materiales' @> '[{"nombre": "Sub base"}]'::jsonb
                   and not public.datos_campo() -> 'materiales' @> '[{"nombre": "Relleno Bayunca"}]'::jsonb,
  'el conductor ve los materiales de H&N y no los del proveedor');
reset role;
-- 13. Combustible como lo despacha H&N: tres decimales, precio y recibo ----------------------
select public._como('comb');
set local role authenticated;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones,
                             precio_galon, ciudad, valor_cop, recibo, capturado_en)
values ('00000000-0000-0000-0000-0000000000d3', auth.uid(), public._eq('VOL-01'), current_date, 9515,
        'ACPM', 55.147, 10880, 'Cartagena', 600000, '140', now());
reset role;
select public._afirmar((select galones = 55.147 and precio_galon = 10880 and recibo = '140'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000000d3'),
  'el tanqueo guarda galones con tres decimales, precio del galón y recibo');
select public._como('admin');
select public.corregir_reporte('tanqueos', (select id from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000000d3'),
                               '{"recibo": "141", "precio_galon": 10840, "ciudad": "Mahates"}'::jsonb, 'Recibo mal copiado');
select public._afirmar((select recibo = '141' from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000000d3'),
  'la administradora corrige recibo y precio con motivo');

-- 13b. HU-32: quién pagó el tanqueo --------------------------------------------------------------
reset role;
select public._como('comb');
set local role authenticated;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones,
                             precio_galon, ciudad, pagado_hyn, capturado_en)
values ('00000000-0000-0000-0000-0000000032a1', auth.uid(), public._eq('VOL-01'), current_date, 9516, 'ACPM', 10, 10840, 'Cartagena', true, now()),
       ('00000000-0000-0000-0000-0000000032a2', auth.uid(), public._eq('VOL-01'), current_date, 9517, 'ACPM', 10, 10840, 'Cartagena', null, now()),
       ('00000000-0000-0000-0000-0000000032a3', auth.uid(), public._eq('VOL-01'), current_date, 9518, 'ACPM', 10, 10840, 'Cartagena', null, now());
do $$ begin
  perform public.marcar_pago_tanqueos(array[]::uuid[], true);
  raise exception 'FALLÓ: el encargado marcó pagos en lote';
exception when insufficient_privilege then raise notice 'ok  solo la administradora marca pagos en lote'; end $$;
reset role;
select public._afirmar((select pagado_hyn from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000032a1')
                   and (select b.pagado_hyn is null and b.estado = a.estado
                               and b.motivo_revision is not distinct from a.motivo_revision
                          from public.tanqueos a, public.tanqueos b
                         where a.client_id = '00000000-0000-0000-0000-0000000032a1'
                           and b.client_id = '00000000-0000-0000-0000-0000000032a2'),
  'el tanqueo guarda quién pagó; sin marcar llega igual y no queda a revisar por eso');
update public.tanqueos set estado = 'anulado' where client_id = '00000000-0000-0000-0000-0000000032a3';
select public._como('admin');
set local role authenticated;
select public._afirmar(public.marcar_pago_tanqueos(
    (select array_agg(id) from public.tanqueos where client_id::text like '%0032a_'), true) = 1,
  'marcar en lote cambia solo los que faltan y no toca los anulados');
select public._afirmar((select c.motivo = 'Se marcó quién pagó el tanqueo'
                          from public.cambios_reporte('tanqueos', (select id from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000032a2')) c
                         limit 1),
  'el pago marcado en lote queda en el historial del tanqueo');
select public.corregir_reporte('tanqueos', (select id from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000032a1'),
                               '{"pagado_hyn": false}'::jsonb, 'Lo cobró la estación');
select public._afirmar((select pagado_hyn = false from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000032a1'),
  'quién pagó se corrige con motivo');
select public.corregir_reporte('tanqueos', (select id from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000032a1'),
                               jsonb_build_object('equipo_id', null, 'obra_id', (select id from public.obras order by nombre limit 1),
                                                  'combustible', 'gasolina', 'galones', 12, 'valor_cop', 130080, 'entregado_a_nombre', 'Bodeguero'),
                               'Era para la bodega');
select public._afirmar((select equipo_id is null and obra_id = (select id from public.obras order by nombre limit 1)
                               and combustible = 'gasolina' and galones = 12 and valor_cop = 130080 and entregado_a_nombre = 'Bodeguero'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000032a1'),
  'la administradora corrige máquina, obra, combustible, galones, valor total y quién recibió');
reset role;
-- No cuentan en los totales que revisan las pruebas de más abajo
delete from public.tanqueos where client_id::text like '%0032a_';
select public._como('admin');

-- 14. Control diario según MTO-PRC-003: actividad, lluvia y sin acceso, ingeniero, tarifa ------
select public._como('op1');
set local role authenticated;
select public._afirmar(public.datos_campo() -> 'actividades' @> '[{"nombre": "Cargue de volqueta"}]'::jsonb,
  'el operador baja la lista de actividades');
select public._afirmar(not exists (select 1 from public.tarifas_equipo),
  'el operador no ve las tarifas por hora');
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, novedades,
                                     actividad_id, capturado_en)
values ('00000000-0000-0000-0000-0000000000e4', auth.uid(), public._eq('EXC-01'), current_date, 1046,
        array['lluvia', 'sin_acceso']::public.novedad_diaria[],
        (select id from public.actividades where nombre = 'Excavación'), now())
on conflict (client_id) do nothing;
do $$ begin
  insert into public.actividades (nombre) values ('Inventada');
  raise exception 'FALLÓ: el operador creó una actividad';
exception when insufficient_privilege then raise notice 'ok  el operador no crea actividades';
end $$;
reset role;
select public._afirmar((select novedades = array['lluvia', 'sin_acceso']::public.novedad_diaria[] and actividad_id is not null
                          from public.reportes_diarios where client_id = '00000000-0000-0000-0000-0000000000e4'),
  'el control diario guarda la actividad y las novedades lluvia y sin acceso');
select public._afirmar((select tarifa_hora from public.tarifas_equipo where equipo_id = public._eq('MN-01')) = 90000,
  'tarifa por hora de la lista de maquinaria');
set local role anon;
do $$ begin
  perform 1 from public.actividades;
  raise exception 'FALLÓ: anónimo leyó actividades';
exception when insufficient_privilege then raise notice 'ok  sin sesión no se leen actividades';
end $$;
reset role;

-- 15. Viajes: canteras y recibo; obra con contratista -----------------------------------
select public._como('volq');
set local role authenticated;
select public._afirmar(public.datos_campo() -> 'canteras' ? 'Arroyo Hondo',
  'el conductor baja las canteras de H&N');
insert into public.viajes_material (client_id, conductor_id, equipo_id, fecha, material_id, cantera, m3, recibo, capturado_en)
values ('00000000-0000-0000-0000-0000000000f5', auth.uid(), public._eq('VOL-01'), current_date,
        (select id from public.materiales where nombre = 'Afirmado'), 'Arroyo Hondo', 15, 'R-2040', now())
on conflict (client_id) do nothing;
do $$ begin
  insert into public.canteras (nombre) values ('Inventada');
  raise exception 'FALLÓ: el conductor creó una cantera';
exception when insufficient_privilege then raise notice 'ok  el conductor no crea canteras';
end $$;
reset role;
select public._afirmar((select recibo = 'R-2040' from public.viajes_material where client_id = '00000000-0000-0000-0000-0000000000f5'),
  'el viaje guarda el número de remisión');
select public._como('admin');
set local role authenticated;
update public.obras set contratista = 'UT SLG 23' where nombre = 'Segunda obra';
select public.corregir_reporte('viajes_material',
  (select id from public.viajes_material where client_id = '00000000-0000-0000-0000-0000000000f5'),
  '{"recibo": "R-2041"}'::jsonb, 'Remisión mal digitada');
reset role;
select public._afirmar((select contratista = 'UT SLG 23' from public.obras where nombre = 'Segunda obra'),
  'la administradora pone el contratista de la obra');
select public._afirmar((select recibo = 'R-2041' from public.viajes_material where client_id = '00000000-0000-0000-0000-0000000000f5'),
  'la administradora corrige el recibo del viaje');

-- 16. HU-31: permiso para tanquear por máquina (desde el 21-dic-2026) -------------------------
select public._como('op1');
set local role authenticated;
select public._afirmar(public.datos_campo() -> 'tanquea' = 'false'::jsonb
                   and public.datos_campo() -> 'obras_tanqueo' = 'null'::jsonb
                   and public.datos_campo() -> 'equipos' = 'null'::jsonb,
  'el operador sin permiso no baja datos de tanqueo');
do $$ begin
  insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, capturado_en)
  values (gen_random_uuid(), auth.uid(), public._eq('EXC-02'), current_date, 100, 'ACPM', 10, now());
  raise exception 'FALLÓ: un operador sin permiso guardó un tanqueo';
exception when insufficient_privilege then raise notice 'ok  el operador sin permiso no guarda tanqueos';
end $$;
do $$ begin
  insert into public.permisos_tanqueo (perfil_id, equipo_id) values (auth.uid(), public._eq('EXC-02'));
  raise exception 'FALLÓ: el operador se dio permiso';
exception when insufficient_privilege then raise notice 'ok  el operador no se da permiso a sí mismo';
end $$;
reset role;

select public._como('admin');
set local role authenticated;
-- Dos máquinas para op1: EXC-02 y la suya (EXC-01).
insert into public.permisos_tanqueo (perfil_id, equipo_id, desde)
values ('00000000-0000-0000-0000-000000000001', public._eq('EXC-02'), now() - interval '1 day'),
       ('00000000-0000-0000-0000-000000000001', public._eq('EXC-01'), now() - interval '1 day');
do $$ begin
  insert into public.permisos_tanqueo (perfil_id, equipo_id) values ('00000000-0000-0000-0000-000000000001', public._eq('EXC-02'));
  raise exception 'FALLÓ: dos permisos a la vez para la misma máquina';
exception when exclusion_violation then raise notice 'ok  no se repite el permiso de la misma máquina';
end $$;
do $$ begin
  insert into public.permisos_tanqueo (perfil_id, obra_id) values ('00000000-0000-0000-0000-000000000001', (select id from public.obras limit 1));
  raise exception 'FALLÓ: se dio un permiso por obra';
exception when check_violation then raise notice 'ok  ya no se dan permisos por obra';
end $$;
select public.ubicar_equipo(public._eq('MT-01'), (select id from public.obras where nombre = 'Segunda obra'), now() - interval '2 hours');
reset role;

select public._como('op1');
set local role authenticated;
select public._afirmar(public.datos_campo() -> 'tanquea' = 'true'::jsonb
                   and jsonb_array_length(public.datos_campo() -> 'equipos') = 2
                   and public.datos_campo() -> 'equipos' @> jsonb_build_array(jsonb_build_object('codigo', 'EXC-02'))
                   and public.datos_campo() -> 'equipos' @> jsonb_build_array(jsonb_build_object('codigo', 'EXC-01'))
                   and jsonb_array_length(public.datos_campo() -> 'obras_tanqueo') = 1,
  'con permiso, el operador baja solo sus máquinas autorizadas');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones,
                             precio_galon, ciudad, entregado_a_id, capturado_en)
values ('00000000-0000-0000-0000-0000000031a1', auth.uid(), public._eq('EXC-02'), current_date, 9600, 'ACPM', 12.5,
        10880, 'Cartagena', '00000000-0000-0000-0000-000000000002', now()),
       ('00000000-0000-0000-0000-0000000031a2', auth.uid(), public._eq('EXC-01'), current_date, 1200, 'ACPM', 8,
        10880, 'Cartagena', auth.uid(), now()),
       ('00000000-0000-0000-0000-0000000031a3', auth.uid(), public._eq('MT-01'), current_date, 500, 'gasolina', 1.5,
        15990, 'Cartagena', null, now()),
       ('00000000-0000-0000-0000-0000000031a5', auth.uid(), public._eq('EXC-02'), current_date, 9601, 'ACPM', 3,
        null, 'Cartagena', '00000000-0000-0000-0000-000000000002', now());
-- La ciudad del combustible es obligatoria: sin ella también llega a revisar.
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones,
                             precio_galon, ciudad, entregado_a_id, capturado_en)
values ('00000000-0000-0000-0000-0000000031a6', auth.uid(), public._eq('EXC-02'), current_date, 9602, 'ACPM', 3,
        10880, '   ', '00000000-0000-0000-0000-000000000002', now()),
       ('00000000-0000-0000-0000-0000000031a7', auth.uid(), public._eq('EXC-02'), current_date, 9603, 'ACPM', 3,
        0, ' Mahates ' || repeat('x', 80), '00000000-0000-0000-0000-000000000002', now());
reset role;
select public._afirmar((select estado = 'a_revisar' and ciudad is null and motivo_revision like '%sin ciudad del combustible%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a6'),
  'un tanqueo sin ciudad se guarda y llega a revisar');
select public._afirmar((select ciudad like 'Mahates%' and length(ciudad) <= 60 and estado = 'a_revisar'
                               and motivo_revision like '%sin precio del galón%' and motivo_revision not like '%sin ciudad%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a7'),
  'una ciudad muy larga se recorta y un precio en cero cuenta como sin precio');
select public._afirmar((select estado = 'enviado' from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a1'),
  'el operador con permiso tanquea esa máquina');
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%sin precio del galón%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a5'),
  'un tanqueo sin precio del galón se guarda y llega a revisar');
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%despachó y recibió la misma persona%'
                          and motivo_revision not like '%no tiene autorizada%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a2'),
  'tanquear su propia máquina, aunque esté autorizada, llega a revisar');
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%no tiene autorizada%'
                          and obra_id = (select id from public.obras where nombre = 'Segunda obra')
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a3'),
  'una máquina sin autorizar se guarda con la obra de la máquina y llega a revisar');

select public._como('comb');
set local role authenticated;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, capturado_en)
values ('00000000-0000-0000-0000-0000000031b1', auth.uid(), public._eq('MT-01'), current_date, 500, 'gasolina', 1.2, 15990, 'Cartagena', now()),
       ('00000000-0000-0000-0000-0000000031b3', auth.uid(), public._eq('EXC-02'), current_date, 9605, 'ACPM', 2, 10880, 'Cartagena', now());
reset role;
select public._afirmar((select estado = 'a_revisar' from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031b1'),
  'el encargado fuera de su obra y sin permiso: a revisar');
select public._afirmar((select estado = 'enviado' from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031b3'),
  'el encargado tanquea cualquier máquina de su obra sin permiso');
select public._como('admin');
set local role authenticated;
insert into public.permisos_tanqueo (perfil_id, equipo_id)
values ('00000000-0000-0000-0000-0000000000c0', public._eq('MT-01'));
-- Los permisos del operador se cierran hace una hora.
update public.permisos_tanqueo set hasta = now() - interval '1 hour'
 where perfil_id = '00000000-0000-0000-0000-000000000001';
reset role;
select public._como('comb');
set local role authenticated;
select public._afirmar(jsonb_array_length(public.datos_campo() -> 'obras_tanqueo') = 1
                   and public.datos_campo() -> 'equipos' @> jsonb_build_array(jsonb_build_object('codigo', 'MT-01')),
  'el encargado sigue con su obra y baja todas las máquinas');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, capturado_en)
values ('00000000-0000-0000-0000-0000000031b2', auth.uid(), public._eq('MT-01'), current_date, 500, 'gasolina', 1.3, 15990, 'Cartagena', now());
reset role;
select public._afirmar((select estado = 'enviado' from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031b2'),
  'con permiso para una máquina de otra obra, el encargado la tanquea');
select public._como('op1');
set local role authenticated;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, capturado_en)
values ('00000000-0000-0000-0000-0000000031a4', auth.uid(), public._eq('EXC-02'), current_date, 9610, 'ACPM', 5, 10880, 'Cartagena', now());
select public._afirmar(public.datos_campo() -> 'tanquea' = 'false'::jsonb
                   and public.datos_campo() -> 'equipos' = 'null'::jsonb, 'con el permiso cerrado ya no baja datos de tanqueo');
reset role;
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%no tiene autorizada%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000031a4'),
  'un tanqueo después de cerrado el permiso se guarda y llega a revisar');
select public._como('volq');
set local role authenticated;
select public._afirmar((select count(*) from public.permisos_tanqueo) = 0, 'el conductor no ve permisos ajenos');
reset role;

-- 12. HU-04 y HU-05: obras y equipos desde el panel --------------------------------------------
select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.guardar_equipo('{"codigo": "RAN-09", "tipo": "RANA"}');
  raise exception 'FALLÓ: un operador creó un equipo';
exception when insufficient_privilege then raise notice 'ok  un operador no crea equipos';
end $$;
reset role;

select public._como('admin');
set local role authenticated;
select public._afirmar(public.siguiente_codigo('RAN') ~ '^RAN-[0-9]{2}$', 'el sistema propone el código del menor');
select public.guardar_equipo(jsonb_build_object('codigo', ' exc-77 ', 'tipo', 'EXCAVADORA', 'placa', 'mc123',
  'obra_id', (select id from public.obras where nombre = 'Segunda obra'), 'tarifa_hora', '180000'));
select public._afirmar((select e.codigo = 'EXC-77' and e.unidad = 'h' and e.placa = 'MC123' and t.tarifa_hora = 180000
                               and u.obra_id = (select id from public.obras where nombre = 'Segunda obra')
                          from public.equipos e join public.tarifas_equipo t on t.equipo_id = e.id
                          join public.ubicaciones_equipo u on u.equipo_id = e.id and u.hasta is null
                         where e.codigo = 'EXC-77'),
  'la administradora crea una máquina con su obra y su valor hora');
do $$ begin
  perform public.guardar_equipo('{"codigo": "EXC-77", "tipo": "EXCAVADORA"}');
  raise exception 'FALLÓ: se repitió un código';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  no se repite el código de un equipo';
end $$;
select public.guardar_equipo(jsonb_build_object('id', public._eq('EXC-77'), 'codigo', 'EXC-77', 'tipo', 'EXCAVADORA',
  'marca', 'CAT', 'tarifa_hora', ''));
select public._afirmar((select marca = 'CAT' and placa is null from public.equipos where codigo = 'EXC-77')
                   and not exists (select 1 from public.tarifas_equipo where equipo_id = public._eq('EXC-77')),
  'editar un equipo cambia sus datos y puede borrar su valor hora');

select public.guardar_obra('{"nombre": "Tercera obra", "contratista": "UT SLG 23"}');
do $$ begin
  perform public.guardar_obra(jsonb_build_object('id', (select id from public.obras where nombre = 'Segunda obra'),
                                                 'nombre', 'Segunda obra', 'activa', false));
  raise exception 'FALLÓ: se cerró una obra con máquinas';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  no se cierra una obra con máquinas (%)', sqlerrm;
end $$;
select public.guardar_obra(jsonb_build_object('id', (select id from public.obras where nombre = 'Tercera obra'),
                                              'nombre', 'Tercera obra', 'contratista', 'UT SLG 23', 'activa', false));
select public._afirmar((select not activa and cierre is not null from public.obras where nombre = 'Tercera obra'),
  'una obra vacía se cierra con fecha');
do $$ begin
  perform public.guardar_equipo(jsonb_build_object('id', public._eq('EXC-77'), 'codigo', 'EXC-77', 'tipo', 'EXCAVADORA',
    'obra_id', (select id from public.obras where nombre = 'Tercera obra')));
  raise exception 'FALLÓ: se ubicó una máquina en una obra cerrada';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  una obra cerrada no recibe máquinas';
end $$;
select public.guardar_obra(jsonb_build_object('id', (select id from public.obras where nombre = 'Tercera obra'),
                                              'nombre', 'Tercera obra', 'activa', true));
select public.guardar_equipo(jsonb_build_object('id', public._eq('EXC-77'), 'codigo', 'EXC-77', 'tipo', 'EXCAVADORA',
  'obra_id', (select id from public.obras where nombre = 'Tercera obra')));
select public._afirmar((select o.activa and o.cierre is null and u.obra_id = o.id
                          from public.obras o join public.ubicaciones_equipo u on u.equipo_id = public._eq('EXC-77') and u.hasta is null
                         where o.nombre = 'Tercera obra'),
  'reabrir la obra le quita el cierre y recibe la máquina');
select public.guardar_equipo(jsonb_build_object('id', public._eq('EXC-77'), 'codigo', 'EXC-77', 'tipo', 'EXCAVADORA',
  'activo', false));
select public._afirmar((select not activo from public.equipos where codigo = 'EXC-77')
                   and not exists (select 1 from public.ubicaciones_equipo where equipo_id = public._eq('EXC-77') and hasta is null),
  'desactivar una máquina la saca de su obra');
reset role;
select public._afirmar(exists (select 1 from public.auditoria where tabla = 'obras' and despues ? 'activa'),
  'cerrar o reabrir una obra queda en la auditoría');

-- 13. HU-24: rendimiento por equipo ------------------------------------------------------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000009', 'op9@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values ('00000000-0000-0000-0000-000000000009', 'op9', 'Operador Nueve', 'operador');
insert into public.equipos (codigo, tipo, unidad, lectura_base) values ('EXC-88', 'EXCAVADORA', 'h', 1000);
insert into public.tarifas_equipo (equipo_id, tarifa_hora) values (public._eq('EXC-88'), 100000);
select public._como('admin');
select public.ubicar_equipo(public._eq('EXC-88'), (select id from public.obras where nombre like 'Obra piloto%'), now() - interval '30 days');
select public.asignar_operador('00000000-0000-0000-0000-000000000009', public._eq('EXC-88'), now() - interval '20 days');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000009', true);
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, hubo_standby, novedades, capturado_en)
values ('00000000-0000-0000-0000-0000000024d1', '00000000-0000-0000-0000-000000000009', public._eq('EXC-88'),
        current_date - 3, 1008, false, '{}', now() - interval '3 days'),
       ('00000000-0000-0000-0000-0000000024d2', '00000000-0000-0000-0000-000000000009', public._eq('EXC-88'),
        current_date - 2, 1017, true, '{lluvia}', now() - interval '2 days');
select public._como('comb');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, valor_cop, capturado_en)
values ('00000000-0000-0000-0000-0000000024e1', '00000000-0000-0000-0000-0000000000c0', public._eq('EXC-88'),
        current_date - 3, 1000, 'ACPM', 20, 10000, 'Cartagena', null, now() - interval '3 days'),
       ('00000000-0000-0000-0000-0000000024e2', '00000000-0000-0000-0000-0000000000c0', public._eq('EXC-88'),
        current_date - 2, 1009, 'ACPM', 14, null, 'Cartagena', 150000, now() - interval '2 days'),
       ('00000000-0000-0000-0000-0000000024e3', '00000000-0000-0000-0000-0000000000c0', public._eq('EXC-88'),
        current_date - 1, 1017, 'ACPM', 6, null, 'Cartagena', null, now() - interval '1 day');
insert into public.equipos (codigo, tipo, unidad) values ('VOL-88', 'VOLQUETA', 'km');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, capturado_en)
values ('00000000-0000-0000-0000-0000000024f1', '00000000-0000-0000-0000-0000000000c0', public._eq('VOL-88'),
        current_date - 3, 50000, 'ACPM', 10, 10000, 'Cartagena', now() - interval '3 days'),
       ('00000000-0000-0000-0000-0000000024f2', '00000000-0000-0000-0000-0000000000c0', public._eq('VOL-88'),
        current_date - 1, 50300, 'ACPM', 20, 10000, 'Cartagena', now() - interval '1 day');
reset role;
update public.tanqueos set estado = 'anulado' where client_id = '00000000-0000-0000-0000-0000000024e3';

select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.rendimiento_equipos(current_date - 7, current_date);
  raise exception 'FALLÓ: un operador vio el rendimiento';
exception when insufficient_privilege then raise notice 'ok  un operador no ve el rendimiento ni las tarifas';
end $$;
reset role;

select public._como('admin');
set local role authenticated;
select public._afirmar((select horas = 17 and dias_reportados = 2 and dias_standby = 1 and dias_novedad = 1
                               and galones = 34 and tanqueos = 2 and costo_combustible = 350000
                               and gal_hora = 1.56 and costo_hora = 16667 and tramos = 1 and tarifa_hora = 100000
                               and valor_cobrado = 1700000 and galones_sin_costo = 0
                          from public.rendimiento_equipos(current_date - 7, current_date) where codigo = 'EXC-88'),
  'rendimiento: horas del control diario, galones, gal/h y costo por hora de tanqueo a tanqueo frente al valor cobrado (sin anulados)');
select public._afirmar((select tramos = 0 and gal_hora is not null
                          from public.rendimiento_equipos(current_date - 3, current_date - 3) where codigo = 'EXC-88'),
  'rendimiento: con solo el primer tanqueo (la base) el gal/h es el promedio estimado');
select public._afirmar((public.param('horas_jornada') #>> '{}')::numeric = 8, 'rendimiento: la jornada es de 8 horas');
select public._afirmar((select utilizacion is not null and utilizacion > 0 and utilizacion < 1
                          from public.rendimiento_equipos(current_date - 7, current_date) where codigo = 'EXC-88'),
  'rendimiento: utilización sobre la jornada');
select public._afirmar((select km = 300 and km_gal = 15 and costo_km = 667 and tramos = 1 and gal_hora is null
                          from public.rendimiento_equipos(current_date - 7, current_date) where codigo = 'VOL-88'),
  'rendimiento: volqueta en km/gal y costo por km de tanqueo a tanqueo (el primero es la base)');
select public._afirmar(not exists (select 1 from public.rendimiento_equipos(current_date - 7, current_date,
                                     (select id from public.obras where nombre = 'Segunda obra')) where codigo = 'EXC-88'),
  'rendimiento: el filtro de obra deja fuera lo de otras obras');
do $$ begin
  perform public.rendimiento_equipos(current_date, current_date - 1);
  raise exception 'FALLÓ: aceptó un periodo al revés';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  rendimiento: revisa las fechas';
end $$;
reset role;

-- 14. HU-22: el día de la flota ---------------------------------------------------------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000008', 'op8@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values ('00000000-0000-0000-0000-000000000008', 'op8', 'Operador Ocho', 'operador');
insert into public.equipos (codigo, tipo, unidad) values ('EXC-66', 'EXCAVADORA', 'h');
select public._como('admin');
select public.ubicar_equipo(public._eq('EXC-66'), (select id from public.obras where nombre like 'Obra piloto%'), now() - interval '2 days');
select public.asignar_operador('00000000-0000-0000-0000-000000000008', public._eq('EXC-66'), now() - interval '1 day');

select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.tablero_hoy();
  raise exception 'FALLÓ: un operador vio el tablero';
exception when insufficient_privilege then raise notice 'ok  un operador no ve el tablero';
end $$;
reset role;

select public._como('admin');
set local role authenticated;
select public._afirmar((select bool_and(coalesce(r >= lag_r, true)) from (
                          select r, lag(r) over (order by i) as lag_r from (
                            select i, case x ->> 'estado' when 'no_apto' then 1 when 'restringido' then 2 when 'varado' then 3
                                        when 'mantenimiento' then 4 when 'fuera_servicio' then 5 else 6 end as r
                              from jsonb_array_elements(public.tablero_hoy() -> 'equipos') with ordinality as t (x, i)) a) b),
  'tablero: los equipos van del peor estado al mejor (No apto y Restringido primero)');
select public._afirmar(public.tablero_hoy() -> 'sin_preoperacional' @> '[{"persona": "Operador Ocho", "equipo": "EXC-66"}]'
                   and public.tablero_hoy() -> 'sin_control_diario' @> '[{"persona": "Operador Ocho"}]',
  'tablero: dice quién no ha enviado el preoperacional ni el control diario de hoy');
select public._afirmar(not (public.tablero_hoy((select id from public.obras where nombre = 'Segunda obra'))
                              -> 'sin_preoperacional' @> '[{"persona": "Operador Ocho"}]'),
  'tablero: el filtro de obra deja fuera a los de otra obra');
select public._afirmar((select (t -> 'novedades' ->> 'abiertas')::int >= 0
                           and (t -> 'vobo_pendientes' ->> 'total')::int >= (t -> 'vobo_pendientes' ->> 'restringidos')::int
                           and jsonb_typeof(t -> 'solicitudes') = 'array'
                           and t ? 'firma_pendientes'
                          from public.tablero_hoy() t),
  'tablero: novedades, Vo.Bo., firmas y pedidos de combustible');
select public._afirmar((select (public.tablero_hoy() -> 'vobo_pendientes' ->> 'total')::int = count(*) from public.preoperacionales
                         where concepto = 'RESTR' and vobo_en is null and estado <> 'anulado')
                   and not exists (select 1 from jsonb_array_elements(public.tablero_hoy() -> 'vobo_pendientes' -> 'lista') x
                                    where x ->> 'concepto' <> 'RESTR'),
  'tablero: solo los Restringidos esperan Vo.Bo.');
reset role;

-- 15. HU-29: resúmenes que elige la administradora -------------------------------------------
select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.ejecutar_resumen('r1_flota_por_obra', current_date - 6, current_date);
  raise exception 'FALLÓ: un operador vio un resumen';
exception when insufficient_privilege then raise notice 'ok  un operador no ve los resúmenes';
end $$;
do $$ begin
  update public.resumenes set activo = false where clave = 'r1_flota_por_obra';
  if found then raise exception 'FALLÓ: un operador cambió el catálogo'; end if;
  raise notice 'ok  un operador no cambia el catálogo de resúmenes';
end $$;
reset role;

select public._como('admin');
set local role authenticated;
select public._afirmar((select count(*) = 8 from public.resumenes where activo),
  'resúmenes: los 8 (R1 a R8) activos');
select public._afirmar(jsonb_typeof(public.ejecutar_resumen(k, current_date - 6, current_date)) = 'array', 'resumen ' || k || ' responde')
  from unnest(array['r1_flota_por_obra', 'r2_novedades_abiertas', 'r3_cumplimiento_operador', 'r4_consumo_equipo',
                    'r5_semana_obra', 'r6_disciplina_vobo', 'r7_utilizacion', 'r8_combustible_despachado']) k;
select public._afirmar((select (x ->> 'dias_con_maquina')::int > 0 and (x ->> 'dias_control')::int <= (x ->> 'dias_con_maquina')::int
                               and (x ->> 'pct_control')::numeric between 0 and 1
                          from jsonb_array_elements(public.ejecutar_resumen('r3_cumplimiento_operador', current_date - 6, current_date)) x
                         where x ->> 'operador' = 'Operador Nueve'),
  'R3: días con máquina y % de control diario por operador');
select public._afirmar((select (x ->> 'galones')::numeric >= 34 and (x ->> 'horas')::numeric >= 17
                          from jsonb_array_elements(public.ejecutar_resumen('r5_semana_obra', current_date - 6, current_date)) x
                         where x ->> 'obra' like 'Obra piloto%'),
  'R5: horas y galones de la semana por obra');
select public._afirmar((select sum((x ->> 'controles')::int) > 0 and not bool_or(x ? 'sin_vobo')
                               and bool_and((x ->> 'hay_atraso')::boolean = ((x ->> 'controles_sin_firma')::int + (x ->> 'firmados_tarde')::int > 0))
                          from jsonb_array_elements(public.ejecutar_resumen('r6_disciplina_vobo', current_date - 6, current_date)) x),
  'R6: controles sin la firma de la obra; el Vo.Bo. ya no cuenta como atraso');
select public._afirmar((select (x ->> 'galones')::numeric = 34 and (x ->> 'tanqueos')::int = 2 and x ->> 'combustible' = 'ACPM'
                          from jsonb_array_elements(public.ejecutar_resumen('r8_combustible_despachado', current_date - 6, current_date)) x
                         where x ->> 'equipo' = 'EXC-88'),
  'R8: galones despachados por obra y equipo (sin anulados)');
select public._afirmar((select (x ->> 'galones')::numeric = 34
                          from jsonb_array_elements(public.ejecutar_resumen('r4_consumo_equipo', current_date - 6, current_date)) x
                         where x ->> 'equipo' = 'EXC-88'),
  'R4: consumo del periodo desde el rendimiento');
select public._afirmar((select x -> 'maquinas' @> '[{"codigo": "EXC-66", "estado": "Apto", "operador": "Operador Ocho"}]'
                               and jsonb_array_length(x -> 'maquinas') = (x ->> 'total')::int
                          from jsonb_array_elements(public.ejecutar_resumen('r1_flota_por_obra', current_date - 6, current_date)) x
                         where x ->> 'obra' like 'Obra piloto%'),
  'R1: cada obra trae sus máquinas con estado y operador');
select public._afirmar((select (x ->> 'horas_disponibles')::numeric > 0
                          from jsonb_array_elements(public.ejecutar_resumen('r7_utilizacion', current_date - 6, current_date)) x
                         where x ->> 'equipo' = 'EXC-88'),
  'R7: horas disponibles de lunes a sábado por la jornada');
update public.resumenes set activo = false, orden = 9 where clave = 'r2_novedades_abiertas';
insert into public.preferencias_tablero (modo_semana, dia_inicio) values ('dia_inicio', 4)
on conflict (perfil_id) do update set modo_semana = excluded.modo_semana, dia_inicio = excluded.dia_inicio;
select public._afirmar((select not activo from public.resumenes where clave = 'r2_novedades_abiertas')
                   and (select dia_inicio = 4 from public.preferencias_tablero where perfil_id = auth.uid()),
  'la administradora oculta un resumen y guarda su corte de semana (jueves)');
select public._afirmar(public.inicio_semana('2026-12-17', 4) = '2026-12-17' and public.inicio_semana('2026-12-16', 4) = '2026-12-10',
  'el corte jueves a miércoles agrupa bien');
reset role;

-- 17. HU-06: asignar operadores desde el panel ------------------------------------------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000007', 'op7@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values ('00000000-0000-0000-0000-000000000007', 'op7', 'Operador Siete', 'operador');
insert into public.equipos (codigo, tipo, unidad) values ('EXC-55', 'EXCAVADORA', 'h'), ('EXC-56', 'EXCAVADORA', 'h');
select public._como('admin');
select public.ubicar_equipo(public._eq('EXC-55'), (select id from public.obras where nombre like 'Obra piloto%'), now() - interval '5 days');

select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.cambiar_operador(public._eq('EXC-55'), '00000000-0000-0000-0000-000000000001');
  raise exception 'FALLÓ: un operador asignó una máquina';
exception when insufficient_privilege then raise notice 'ok  un operador no asigna máquinas';
end $$;
do $$ begin
  perform public.historial_equipo(public._eq('EXC-55'));
  raise exception 'FALLÓ: un operador vio el historial';
exception when insufficient_privilege then raise notice 'ok  un operador no ve el historial de la máquina';
end $$;
reset role;

select public._como('admin');
set local role authenticated;
select public.cambiar_operador(public._eq('EXC-55'), '00000000-0000-0000-0000-000000000007', now() - interval '2 days');
select public._afirmar((select perfil_id = '00000000-0000-0000-0000-000000000007' and obra_id = (select id from public.obras where nombre like 'Obra piloto%')
                          from public.asignaciones where equipo_id = public._eq('EXC-55') and vigencia @> now()),
  'cambiar_operador: la persona queda en la máquina y la obra es la de la máquina');
select public.cambiar_operador(public._eq('EXC-55'), '00000000-0000-0000-0000-000000000008', now() - interval '12 hours');
select public._afirmar((select perfil_id = '00000000-0000-0000-0000-000000000008' from public.asignaciones
                          where equipo_id = public._eq('EXC-55') and vigencia @> now())
                   and not exists (select 1 from public.asignaciones where equipo_id = public._eq('EXC-66') and vigencia @> now())
                   and not exists (select 1 from public.asignaciones
                                    where perfil_id = '00000000-0000-0000-0000-000000000007' and vigencia @> now()),
  'cambiar_operador: el nuevo deja su máquina anterior y el de antes queda libre');
do $$ begin
  perform public.cambiar_operador(public._eq('EXC-55'), '00000000-0000-0000-0000-000000000007', now() - interval '3 days');
  raise exception 'FALLÓ: aceptó una fecha antes del último cambio';
exception when others then
  if sqlerrm like '%en esa fecha o después%' then raise notice 'ok  no deja asignar antes del último cambio';
  else raise; end if;
end $$;
do $$ begin
  perform public.cambiar_operador(public._eq('EXC-55'), '00000000-0000-0000-0000-0000000000c0');
  raise exception 'FALLÓ: asignó una máquina a un encargado de combustible';
exception when others then
  if sqlerrm like '%no maneja máquinas%' then raise notice 'ok  solo operadores y conductores manejan máquinas';
  else raise; end if;
end $$;
do $$ begin
  perform public.cambiar_operador(public._eq('EXC-55'), '00000000-0000-0000-0000-000000000007', now() + interval '2 days');
  raise exception 'FALLÓ: aceptó una fecha futura';
exception when others then
  if sqlerrm like '%futura%' then raise notice 'ok  no deja asignar con fecha futura';
  else raise; end if;
end $$;
select public.cambiar_operador(public._eq('EXC-55'), null);
select public._afirmar(not exists (select 1 from public.asignaciones where equipo_id = public._eq('EXC-55') and vigencia @> clock_timestamp()),
  'cambiar_operador: sin operador cierra la asignación');
select public._afirmar((select count(*) filter (where tipo = 'operador') = 2 and count(*) filter (where tipo = 'obra') = 1
                               and bool_and(hecho_por is not null)
                          from public.historial_equipo(public._eq('EXC-55'))),
  'historial_equipo: obras y operadores con quién hizo cada cambio');
reset role;

-- 18. HU-12: el operador pide corrección de su reporte de hoy --------------------------------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000009', true);
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, hubo_standby, novedades, capturado_en)
values ('00000000-0000-0000-0000-0000000012a1', '00000000-0000-0000-0000-000000000009', public._eq('EXC-88'),
        public.fecha_local(now()), 1025, false, '{}', now());
set local role authenticated;
select public.pedir_correccion('00000000-0000-0000-0000-0000000012a1', 'Puse mal la lectura final, era 1023');
reset role;
select public._afirmar((select estado = 'a_revisar' and motivo_revision = 'El operador pide corrección: Puse mal la lectura final, era 1023'
                               and lectura_final = 1025
                          from public.reportes_diarios where client_id = '00000000-0000-0000-0000-0000000012a1'),
  'HU-12: pedir corrección lo deja a revisar con la nota, sin cambiar lo reportado');
set local role authenticated;
do $$ begin
  perform public.pedir_correccion('00000000-0000-0000-0000-0000000024d2', 'Quiero corregir el de antier');
  raise exception 'FALLÓ: pidió corrección de un reporte de otro día';
exception when others then
  if sqlerrm like '%reporte de hoy%' then raise notice 'ok  solo se pide corrección del reporte de hoy';
  else raise; end if;
end $$;
do $$ begin
  perform public.pedir_correccion('00000000-0000-0000-0000-0000000012a1', 'no');
  raise exception 'FALLÓ: aceptó una nota vacía';
exception when others then
  if sqlerrm like '%qué hay que corregir%' then raise notice 'ok  la nota es obligatoria';
  else raise; end if;
end $$;
reset role;
select public._como('op1');
set local role authenticated;
do $$ begin
  perform public.pedir_correccion('00000000-0000-0000-0000-0000000012a1', 'No es mío pero lo intento');
  raise exception 'FALLÓ: pidió corrección de un reporte ajeno';
exception when insufficient_privilege then raise notice 'ok  nadie pide corrección de un reporte ajeno';
end $$;
reset role;
select public._como('admin');
set local role authenticated;
select public._afirmar((select bool_or(c.motivo = 'Pedido del operador' and c.hecho_por = 'Operador Nueve')
                          from public.reportes_diarios r, lateral public.cambios_reporte('reportes_diarios', r.id) c
                         where r.client_id = '00000000-0000-0000-0000-0000000012a1'),
  'HU-12: el pedido queda en el historial de cambios con quién lo hizo');
reset role;

-- 22. Liberar un equipo No apto desde el panel (sin repetir el preoperacional) -----------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000006', 'op6@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values ('00000000-0000-0000-0000-000000000006', 'op6', 'Operador Seis', 'operador');
insert into public.equipos (codigo, tipo, unidad) values ('EXC-60', 'EXCAVADORA', 'h');
select public._como('admin');
select public.ubicar_equipo(public._eq('EXC-60'), (select id from public.obras where nombre like 'Obra piloto%'), now() - interval '5 days');
select public.cambiar_operador(public._eq('EXC-60'), '00000000-0000-0000-0000-000000000006', now() - interval '2 days');

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000006', true);
set local role authenticated;
select public._afirmar((public.enviar_preoperacional(public._preop('EXC-60', array[1, 2])) ->> 'concepto') = 'NO_APTO',
  'liberar: el preoperacional sale NO APTO (crítico 1 y no crítico 2)');
insert into public.reportes_diarios (client_id, operador_id, equipo_id, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-0000000060a1', auth.uid(), public._eq('EXC-60'), 100, now());
do $$ begin
  perform public.liberar_equipo(public._eq('EXC-60'), 'OT-60', 'Mecánico');
  raise exception 'FALLÓ: un operador liberó su equipo';
exception when insufficient_privilege then raise notice 'ok  solo la administradora libera un equipo';
end $$;
reset role;
select public._afirmar((select motivo_revision like '%No apto%' from public.reportes_diarios
                         where client_id = '00000000-0000-0000-0000-0000000060a1'),
  'antes de liberar, el control diario sin varado ni mantenimiento queda a revisar');

select public._como('admin');
set local role authenticated;
do $$ begin
  perform public.liberar_equipo(public._eq('EXC-60'), '  ', 'Mecánico');
  raise exception 'FALLÓ: liberó sin orden de trabajo';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
  raise notice 'ok  liberar pide la orden de trabajo';
end $$;
select public._afirmar(public.liberar_equipo(public._eq('EXC-60'), 'OT-60', 'Mecánico de prueba') = 1,
  'liberar cierra la novedad crítica abierta');
select public._afirmar((select estado from public.equipos where codigo = 'EXC-60') = 'restringido',
  'liberado, el equipo queda Restringido por la falla no crítica que sigue abierta');
select public._afirmar((select liberado_en is not null and liberado_por = auth.uid() from public.preoperacionales
                         where equipo_id = public._eq('EXC-60')),
  'el preoperacional NO APTO queda liberado con quién y cuándo');
select public._afirmar((select orden_trabajo = 'OT-60' and mecanico_nombre = 'Mecánico de prueba' from public.novedades
                         where equipo_id = public._eq('EXC-60') and critico),
  'la novedad crítica guarda la orden de trabajo y el mecánico');
do $$ begin
  perform public.liberar_equipo(public._eq('EXC-60'), 'OT-61', 'Mecánico');
  raise exception 'FALLÓ: liberó un equipo sin fallas críticas';
exception when others then
  if sqlerrm like '%fallas críticas%' then raise notice 'ok  no se libera un equipo sin fallas críticas abiertas';
  else raise; end if;
end $$;
reset role;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000006', true);
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-0000000060a2', auth.uid(), public._eq('EXC-60'), 108, now()),
       ('00000000-0000-0000-0000-0000000060a3', auth.uid(), public._eq('EXC-60'), 108, now() - interval '10 minutes');
reset role;
select public._afirmar((select coalesce(motivo_revision, '') not like '%No apto%' from public.reportes_diarios
                         where client_id = '00000000-0000-0000-0000-0000000060a2'),
  'después de liberar, el control diario ya no se limita a varado o mantenimiento');
select public._afirmar((select motivo_revision like '%No apto%' from public.reportes_diarios
                         where client_id = '00000000-0000-0000-0000-0000000060a3'),
  'un control hecho sin señal antes de liberar conserva la regla aunque llegue después');

-- 23. Equipos sin obra fija y conductores de vehículos (18-dic) ---------------------------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000b2', 'cond2@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol, licencia_numero)
values ('00000000-0000-0000-0000-0000000000b2', 'cond2', 'Conductor Dos', 'volquetero', 'LIC-9');
select public._como('admin');
set local role authenticated;
create temp table _vh as select public.guardar_equipo('{"codigo": "VH-90", "tipo": "CAMIONETA", "obra_id": ""}') id;
select public._afirmar(not exists (select 1 from public.ubicaciones_equipo where equipo_id = (select id from _vh)),
  'una camioneta se crea sin obra fija');
do $$ begin
  perform public.cambiar_operador((select id from _vh), '00000000-0000-0000-0000-000000000007');
  raise exception 'FALLÓ: un operador quedó en una camioneta';
exception when others then
  if sqlerrm like '%los vehículos los maneja un conductor%' then raise notice 'ok  un operador no maneja vehículos';
  else raise; end if;
end $$;
do $$ begin
  perform public.cambiar_operador(public._eq('EXC-56'), '00000000-0000-0000-0000-0000000000b2');
  raise exception 'FALLÓ: un conductor quedó en una excavadora';
exception when others then
  if sqlerrm like '%las máquinas de trabajo las maneja un operador%' then raise notice 'ok  un conductor no maneja máquinas de trabajo';
  else raise; end if;
end $$;
select public.cambiar_operador((select id from _vh), '00000000-0000-0000-0000-0000000000b2', now() - interval '3 hours');
select public._afirmar((select obra_id is null from public.asignaciones
                         where perfil_id = '00000000-0000-0000-0000-0000000000b2' and vigencia @> now()),
  'el conductor de una camioneta sin obra fija queda asignado sin obra');
reset role;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b2', true);
set local role authenticated;
insert into public.viajes_material (client_id, conductor_id, equipo_id, fecha, material_id, m3, capturado_en)
values ('00000000-0000-0000-0000-0000000019a1', auth.uid(), (select id from _vh), current_date, 1, 2, now() - interval '1 hour');
insert into public.solicitudes_combustible (client_id, solicitante_id, equipo_id, capturado_en)
values ('00000000-0000-0000-0000-0000000019a2', auth.uid(), (select id from _vh), now() - interval '1 hour');
reset role;
select public._afirmar((select obra_id is null and estado = 'enviado' from public.viajes_material
                         where client_id = '00000000-0000-0000-0000-0000000019a1'),
  'el viaje de una camioneta sin obra fija se guarda sin obra y sin quedar a revisar');

select public._como('comb');
set local role authenticated;
select public._afirmar(exists (select 1 from public.solicitudes_combustible where client_id = '00000000-0000-0000-0000-0000000019a2')
                   and (select bool_or(x ->> 'client_id' = '00000000-0000-0000-0000-0000000019a2')
                          from jsonb_array_elements(public.datos_campo() -> 'solicitudes_pendientes') x),
  'cualquier encargado ve el pedido de combustible de una máquina sin obra fija');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, capturado_en)
values ('00000000-0000-0000-0000-0000000019a3', auth.uid(), (select id from _vh), current_date, 50000, 'ACPM', 7, now());
reset role;
select public._afirmar((select t.obra_id = a.obra_id from public.tanqueos t, public.asignaciones a
                         where t.client_id = '00000000-0000-0000-0000-0000000019a3'
                           and a.perfil_id = '00000000-0000-0000-0000-0000000000c0' and a.vigencia @> now()),
  'el tanqueo de una máquina sin obra fija toma la obra del encargado');

select public._como('admin');
set local role authenticated;
select public.guardar_equipo(jsonb_build_object('id', (select id from _vh), 'codigo', 'VH-90', 'tipo', 'CAMIONETA',
                             'obra_id', (select id from public.obras where nombre like 'Obra piloto%')));
select public._afirmar((select o.nombre like 'Obra piloto%' from public.asignaciones a join public.obras o on o.id = a.obra_id
                         where a.perfil_id = '00000000-0000-0000-0000-0000000000b2' and a.vigencia @> clock_timestamp()),
  'al ubicar la camioneta en una obra, su conductor pasa a esa obra');
select public.guardar_equipo(jsonb_build_object('id', (select id from _vh), 'codigo', 'VH-90', 'tipo', 'CAMIONETA', 'obra_id', ''));
select public._afirmar((select obra_id is null from public.asignaciones
                         where perfil_id = '00000000-0000-0000-0000-0000000000b2' and vigencia @> clock_timestamp())
                   and not exists (select 1 from public.ubicaciones_equipo
                                    where equipo_id = (select id from _vh) and vigencia @> clock_timestamp()),
  'y al dejarla sin obra fija, el conductor sigue con ella sin obra');
select public._afirmar(not exists (select 1 from jsonb_array_elements(public.tablero_hoy() -> 'sin_control_diario') x
                                    where x ->> 'equipo' = 'VH-90')
                   and exists (select 1 from jsonb_array_elements(public.tablero_hoy() -> 'sin_preoperacional') x
                                where x ->> 'equipo' = 'VH-90' and x ->> 'obra' is null),
  'el conductor de la camioneta debe preoperacional pero no control diario');
select public._afirmar((select x -> 'maquinas' @> '[{"codigo": "VH-90", "operador": "Conductor Dos"}]'
                          from jsonb_array_elements(public.ejecutar_resumen('r1_flota_por_obra', current_date - 6, current_date)) x
                         where x ->> 'obra' = 'Sin obra fija')
                   and not exists (select 1 from jsonb_array_elements(public.ejecutar_resumen('r1_flota_por_obra', current_date - 6, current_date)) x,
                                          jsonb_array_elements(x -> 'maquinas') m where m ->> 'tipo' like 'Rana%'),
  'R1: las máquinas sin obra fija salen en su propio renglón (sin los menores)');
reset role;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b2', true);
set local role authenticated;
create temp table _pvh as select public.enviar_preoperacional(public._preop('VH-90', '{}', p_lectura => 50010)) r;
reset role;
select public._afirmar((select p.obra_id is null and p.estado = 'enviado' from public.preoperacionales p
                         where p.id = (select (r ->> 'id')::uuid from _pvh)),
  'el preoperacional de la camioneta sin obra fija se guarda sin obra y sin quedar a revisar');

-- HU-33: ítems configurables ------------------------------------------------------------
select public._como('admin');
set local role authenticated;
create temp table _it as
  select public.guardar_campo_formulario('{"formulario":"tanqueo","etiqueta":" Bomba ","tipo":"lista","opciones":["Mahates"," Mahates ","","Turbaco"],"obligatorio":true}') bomba,
         public.guardar_campo_formulario('{"formulario":"tanqueo","etiqueta":"Factura","tipo":"texto","llena":"panel"}') factura,
         public.guardar_campo_formulario('{"formulario":"control_diario","etiqueta":"Metros","tipo":"numero","tipos_equipo":["EXCAVADORA"]}') metros;
grant select on _it to public;
select public._afirmar((select etiqueta = 'Bomba' and opciones = '{Mahates,Turbaco}' and orden = 1 from public.campos_formulario
                         where id = (select bomba from _it)),
  'el ítem se guarda limpio: sin espacios, opciones vacías ni repetidas');
do $$ begin
  perform public.guardar_campo_formulario('{"formulario":"tanqueo","etiqueta":"bomba","tipo":"texto"}');
  raise exception 'FALLÓ: dos ítems con el mismo nombre';
exception when others then
  if sqlerrm like 'Ya hay un ítem%' then raise notice 'ok  no hay dos ítems vigentes con el mismo nombre'; else raise; end if;
end $$;
do $$ begin
  perform public.guardar_campo_formulario('{"formulario":"viaje","etiqueta":"Ruta","tipo":"lista","opciones":["Una"]}');
  raise exception 'FALLÓ: lista con una sola opción';
exception when others then
  if sqlerrm like 'Escriba al menos dos%' then raise notice 'ok  una lista pide al menos dos opciones'; else raise; end if;
end $$;
select public.ordenar_campos_formulario(array[(select factura from _it), (select bomba from _it)]);
select public._afirmar((select orden from public.campos_formulario where id = (select factura from _it)) = 1
                   and (select orden from public.campos_formulario where id = (select bomba from _it)) = 2,
  'la administradora ordena los ítems');
reset role;

select public._como('comb');
set local role authenticated;
select public._afirmar((select jsonb_agg(x ->> 'etiqueta') = '["Bomba"]' from jsonb_array_elements(public.datos_campo() -> 'campos_formulario') x),
  'el celular del encargado baja solo los ítems del tanqueo que llena él');
do $$ begin
  perform public.guardar_campo_formulario('{"formulario":"tanqueo","etiqueta":"Colado","tipo":"texto"}');
  raise exception 'FALLÓ: el encargado creó un ítem';
exception when insufficient_privilege then raise notice 'ok  solo la administradora crea ítems'; end $$;
do $$ begin
  insert into public.campos_formulario (formulario, etiqueta, tipo) values ('tanqueo', 'Colado', 'texto');
  raise exception 'FALLÓ: el encargado insertó un ítem';
exception when insufficient_privilege then raise notice 'ok  la RLS tampoco deja insertarlos'; end $$;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, capturado_en, datos_extra)
select x.id::uuid, auth.uid(), (select id from _vh), current_date, 50020, 'ACPM', 5, 10880, 'Cartagena', now(), x.extra
from (values ('00000000-0000-0000-0000-000000003301', jsonb_build_object((select bomba from _it)::text, 'Mahates')),
             ('00000000-0000-0000-0000-000000003302', '{}'::jsonb),
             ('00000000-0000-0000-0000-000000003303', '"dañado"'::jsonb)) x(id, extra);
reset role;
select public._afirmar((select count(*) = 3 and count(distinct (estado, motivo_revision)) = 1 from public.tanqueos
                         where client_id in ('00000000-0000-0000-0000-000000003301', '00000000-0000-0000-0000-000000003302',
                                             '00000000-0000-0000-0000-000000003303')),
  'sin responder un ítem obligatorio el tanqueo se guarda igual, sin motivo de revisión propio');
select public._afirmar((select datos_extra = '{}' from public.tanqueos where client_id = '00000000-0000-0000-0000-000000003303'),
  'unos ítems mal formados no tumban el reporte');

select public._como('op1');
set local role authenticated;
select public._afirmar((select jsonb_agg(x ->> 'etiqueta') = '["Metros"]' from jsonb_array_elements(public.datos_campo() -> 'campos_formulario') x
                         where x ->> 'formulario' = 'control_diario'),
  'el operador baja los ítems del control diario');
reset role;
-- Ítems para una máquina concreta: la del operador, otra, y otra más todo su tipo.
create temp table _maq as select e.id, e.tipo, (select o.id from public.equipos o where o.tipo <> e.tipo order by o.codigo limit 1) otra
  from public.asignaciones a join public.equipos e on e.id = a.equipo_id
 where a.perfil_id = '00000000-0000-0000-0000-000000000001' and a.vigencia @> now();
grant select on _maq to authenticated;
select public._como('admin');
set local role authenticated;
create temp table _im as select
  public.guardar_campo_formulario(jsonb_build_object('formulario', 'control_diario', 'tipo', 'texto', 'etiqueta', 'Solo la suya', 'equipos', jsonb_build_array(id))) suya,
  public.guardar_campo_formulario(jsonb_build_object('formulario', 'control_diario', 'tipo', 'texto', 'etiqueta', 'Solo la otra', 'equipos', jsonb_build_array(otra))) otra,
  public.guardar_campo_formulario(jsonb_build_object('formulario', 'control_diario', 'tipo', 'texto', 'etiqueta', 'Otra y su tipo', 'equipos', jsonb_build_array(otra), 'tipos_equipo', jsonb_build_array(tipo))) mixta
  from _maq;
do $$ begin
  perform public.guardar_campo_formulario(jsonb_build_object('formulario', 'viaje', 'tipo', 'texto', 'etiqueta', 'X', 'equipos', jsonb_build_array(gen_random_uuid())));
  raise exception 'FALLÓ: ítem para una máquina que no existe';
exception when others then
  perform public._afirmar(sqlerrm = 'Hay una máquina que no existe', 'un ítem solo se limita a máquinas que existen');
end $$;
select public.guardar_campo_formulario(jsonb_build_object('id', suya, 'etiqueta', 'Solo la suya', 'tipo', 'texto')) from _im;
select public._afirmar((select equipos = array[(select id from _maq)] from public.campos_formulario where id = (select suya from _im)),
  'editar sin mandar las máquinas no las borra');
reset role;
select public._como('op1');
set local role authenticated;
select public._afirmar((select array_agg(x ->> 'etiqueta' order by x ->> 'etiqueta') = array['Metros', 'Otra y su tipo', 'Solo la suya']
                          from jsonb_array_elements(public.datos_campo() -> 'campos_formulario') x
                         where x ->> 'formulario' = 'control_diario'),
  'el operador baja los de su máquina y los de su tipo, no los de otra máquina');
reset role;
delete from public.campos_formulario where etiqueta in ('Solo la suya', 'Solo la otra', 'Otra y su tipo');

select public._como('admin');
set local role authenticated;
select public.corregir_reporte('tanqueos', t.id, jsonb_build_object('datos_extra', jsonb_build_object((select factura from _it)::text, 'F-10')), 'Llegó la factura')
  from public.tanqueos t where client_id = '00000000-0000-0000-0000-000000003301';
select public._afirmar((select datos_extra = jsonb_build_object((select bomba from _it)::text, 'Mahates', (select factura from _it)::text, 'F-10')
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-000000003301'),
  'la administradora llena un ítem suyo sin perder lo que respondió el celular');
select public._afirmar((select c.motivo = 'Llegó la factura' and c.cambios ? 'datos_extra'
                          from public.tanqueos t, public.cambios_reporte('tanqueos', t.id) c
                         where t.client_id = '00000000-0000-0000-0000-000000003301' limit 1),
  'y el cambio queda en el historial del reporte');
select public.corregir_reporte('tanqueos', t.id, jsonb_build_object('datos_extra', jsonb_build_object((select factura from _it)::text, null)), 'Era de otro tanqueo')
  from public.tanqueos t where client_id = '00000000-0000-0000-0000-000000003301';
select public._afirmar((select not datos_extra ? (select factura from _it)::text from public.tanqueos
                         where client_id = '00000000-0000-0000-0000-000000003301'),
  'una respuesta se puede borrar');
select public.guardar_campo_formulario(jsonb_build_object('id', (select bomba from _it), 'etiqueta', 'Bomba', 'tipo', 'numero',
                                                          'opciones', '["Mahates","Turbaco"]'::jsonb, 'activo', false));
select public._afirmar((select tipo = 'lista' and not activo from public.campos_formulario where id = (select bomba from _it))
                   and (select datos_extra ->> (select bomba from _it)::text = 'Mahates' from public.tanqueos
                         where client_id = '00000000-0000-0000-0000-000000003301'),
  'quitar un ítem conserva lo respondido, y su tipo no cambia');
reset role;
select public._como('comb');
set local role authenticated;
select public._afirmar(jsonb_array_length(public.datos_campo() -> 'campos_formulario') = 0,
  'el ítem quitado ya no baja al celular');
reset role;

-- HU-34: recibo en el control diario, bodega y avisos ------------------------------------
select public._como('comb');
set local role authenticated;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, recibo, capturado_en) values
  ('00000000-0000-0000-0000-000000003401', auth.uid(), null, current_date, 99, 'ACPM', 40, 11170, 'Cartagena', 'B-198', now());
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, recibo, capturado_en) values
  ('00000000-0000-0000-0000-000000003402', auth.uid(), (select id from _vh), current_date, 50100, 'ACPM', 5, 11170, 'Cartagena', '0199', now() + interval '1 minute');
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, recibo, capturado_en) values
  ('00000000-0000-0000-0000-000000003403', auth.uid(), (select id from _vh), current_date, 50090.5, 'ACPM', 5, 11170, 'Cartagena', ' 199', now() + interval '2 minutes');
reset role;
select public._afirmar((select t.equipo_id is null and t.lectura is null and t.estado = 'enviado' and t.obra_id = a.obra_id
                          from public.tanqueos t, public.asignaciones a
                         where t.client_id = '00000000-0000-0000-0000-000000003401'
                           and a.perfil_id = '00000000-0000-0000-0000-0000000000c0' and a.vigencia @> now()),
  'el tanqueo a bodega queda en la obra del encargado, sin máquina ni horómetro y sin quedar a revisar');
-- Bodega con obra escogida en el celular.
insert into public.obras (id, nombre, activa) values
  ('00000000-0000-0000-0000-0000000b0001', 'Bodega otra obra', true),
  ('00000000-0000-0000-0000-0000000b0002', 'Bodega obra cerrada', false);
select public._como('comb');
set local role authenticated;
select public._afirmar((select bool_or(o ->> 'nombre' = 'Bodega otra obra') and not bool_or(o ->> 'nombre' = 'Bodega obra cerrada')
                          from jsonb_array_elements(public.datos_campo() -> 'obras_bodega') o),
  'el encargado baja las obras activas para escoger la de bodega');
insert into public.tanqueos (client_id, despachado_por, equipo_id, obra_id, fecha, combustible, galones, precio_galon, ciudad, capturado_en) values
  ('00000000-0000-0000-0000-000000003404', auth.uid(), null, '00000000-0000-0000-0000-0000000b0001', current_date, 'ACPM', 1, 11170, 'Cartagena', now()),
  ('00000000-0000-0000-0000-000000003405', auth.uid(), null, '00000000-0000-0000-0000-0000000b0002', current_date, 'ACPM', 1, 11170, 'Cartagena', now()),
  ('00000000-0000-0000-0000-000000003406', auth.uid(), (select id from _vh), '00000000-0000-0000-0000-0000000b0001', current_date, 'ACPM', 1, 11170, 'Cartagena', now());
reset role;
select public._afirmar((select obra_id = '00000000-0000-0000-0000-0000000b0001' and estado = 'enviado'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-000000003404'),
  'bodega queda en la obra que escogió el encargado, sin quedar a revisar');
select public._afirmar((select t.obra_id = a.obra_id from public.tanqueos t, public.asignaciones a
                         where t.client_id = '00000000-0000-0000-0000-000000003405'
                           and a.perfil_id = '00000000-0000-0000-0000-0000000000c0' and a.vigencia @> now()),
  'bodega con una obra cerrada queda en la del encargado');
select public._afirmar((select obra_id is distinct from '00000000-0000-0000-0000-0000000b0001'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-000000003406'),
  'con máquina, la obra sigue siendo la de la máquina');
delete from public.tanqueos where client_id in ('00000000-0000-0000-0000-000000003404', '00000000-0000-0000-0000-000000003405', '00000000-0000-0000-0000-000000003406');
select public._afirmar((select estado = 'enviado' from public.tanqueos where client_id = '00000000-0000-0000-0000-000000003402'),
  'una lectura mayor y un recibo nuevo no quedan a revisar');
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%menor que la del tanqueo anterior (50100)%'
                               and motivo_revision like '%recibo repetido%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-000000003403'),
  'lectura menor que la del tanqueo anterior y recibo repetido llegan a revisar, con los dos motivos');
select public._como('admin');
set local role authenticated;
select public._afirmar((select bool_or(x ->> 'equipo' = 'Bodega' and (x ->> 'galones')::numeric = 40)
                          from jsonb_array_elements(public.ejecutar_resumen('r8_combustible_despachado', current_date - 6, current_date)) x),
  'R8: lo de bodega sale en su renglón');
select public._afirmar(not exists (select 1 from public.rendimiento_equipos(current_date - 6, current_date) where equipo_id is null),
  'y no cuenta en el consumo de ninguna máquina');
reset role;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, obra_id, fecha, lectura_final, recibo, capturado_en)
select '00000000-0000-0000-0000-000000003410', '00000000-0000-0000-0000-000000000001', a.equipo_id, a.obra_id,
       current_date - 40, 1, '3094', now() - interval '40 days'
  from public.asignaciones a where a.perfil_id = '00000000-0000-0000-0000-000000000001' and a.vigencia @> now();
select public._como('op1');
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, recibo, capturado_en)
select '00000000-0000-0000-0000-000000003411', auth.uid(), equipo_id, current_date, 9000, '03094', now()
  from public.asignaciones where perfil_id = auth.uid() and vigencia @> now();
reset role;
select public._afirmar((select estado = 'a_revisar' and motivo_revision like '%recibo repetido%' and recibo = '03094'
                          from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003411'),
  'el control diario guarda su recibo, y uno repetido en la máquina llega a revisar');

-- HU-36: cuentas de cobro ------------------------------------------------------------------
-- Fechas viejas (hace 60 días) para no cruzarse con lo demás de estas pruebas.
insert into public.tarifas_equipo (equipo_id, tarifa_hora) values (public._eq('EXC-01'), 150000)
on conflict (equipo_id) do update set tarifa_hora = 150000;
create temp table _cc as select id obra, current_date - 60 desde, current_date - 50 hasta from public.obras order by nombre limit 1;
grant select on _cc to authenticated;
create function public._cuenta(p_id text, p_renglones jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('id', '00000000-0000-0000-0000-0000000037' || p_id, 'cobrar_a', ' Consorcio Vial ', 'nit', '900', 'numero', 41,
                            'obra_id', obra, 'desde', desde, 'hasta', hasta, 'renglones', p_renglones) from _cc
$$;
grant execute on function public._cuenta(text, jsonb) to authenticated;
create function public._combustible(p_valor numeric, variadic p_n text[]) returns jsonb language sql stable as $$
  select jsonb_build_object('tipo', 'combustible', 'equipo_id', public._eq('EXC-01'), 'cantidad', 30.5, 'valor', p_valor,
                            'ids', (select jsonb_agg('00000000-0000-0000-0000-0000000036' || n) from unnest(p_n) n))
$$;
grant execute on function public._combustible(numeric, text[]) to authenticated;
insert into public.reportes_diarios (id, client_id, operador_id, equipo_id, obra_id, fecha, lectura_inicial, lectura_final, hubo_standby, recibo, capturado_en)
select ('00000000-0000-0000-0000-0000000036' || n)::uuid, ('00000000-0000-0000-0000-0000000036' || n)::uuid,
       '00000000-0000-0000-0000-000000000001', public._eq('EXC-01'), obra, desde + n - 10, 0, 1, false, '36' || n, now() - interval '60 days'
  from _cc, generate_series(10, 12) n;
insert into public.viajes_material (id, client_id, conductor_id, equipo_id, obra_id, fecha, material_id, cantera, m3, punto_descargue, capturado_en)
select ('00000000-0000-0000-0000-0000000036' || n)::uuid, ('00000000-0000-0000-0000-0000000036' || n)::uuid,
       '00000000-0000-0000-0000-000000000003', public._eq('VOL-01'), obra, desde, (select min(id) from public.materiales), c, 7, d, now() - interval '60 days'
  from _cc, (values (20, 'Arroyo  hondo', 'Acopio'), (21, ' ARROYO HONDO ', 'acopio'), (22, null, null)) x (n, c, d);
-- Lo que fijan los disparadores al llegar (obra, fecha, lecturas) se pone aquí a mano.
update public.reportes_diarios r set equipo_id = public._eq('EXC-01'), obra_id = c.obra, lectura_inicial = 100, lectura_final = v.f, hubo_standby = (v.f = 100),
       fecha = c.desde + v.n - 10, estado = 'enviado', motivo_revision = null
  from _cc c, (values (10, 100), (11, 108.5), (12, 106)) v (n, f) where r.id = ('00000000-0000-0000-0000-0000000036' || v.n)::uuid;
update public.reportes_diarios set lectura_inicial = 100 where id::text like '00000000-0000-0000-0000-00000000361%';
update public.viajes_material v set equipo_id = public._eq('VOL-01'), obra_id = c.obra, fecha = c.desde, estado = 'enviado', motivo_revision = null
  from _cc c where v.id::text like '00000000-0000-0000-0000-00000000362%';
insert into public.tanqueos (id, client_id, despachado_por, equipo_id, obra_id, fecha, combustible, galones, precio_galon, ciudad, capturado_en)
select ('00000000-0000-0000-0000-0000000036' || n)::uuid, ('00000000-0000-0000-0000-0000000036' || n)::uuid,
       '00000000-0000-0000-0000-000000000001', public._eq('EXC-01'), obra, desde, 'ACPM', 10, 10000, 'Cartagena', now() - interval '60 days' + n * interval '1 minute'
  from _cc, generate_series(30, 33) n;
update public.tanqueos t set equipo_id = case when v.n < 33 then public._eq('EXC-01') end, obra_id = c.obra, fecha = c.desde, estado = 'enviado',
       motivo_revision = null, galones = v.g, precio_galon = v.p, valor_cop = null
  from _cc c, (values (30, 10.5, 10000), (31, 20, 11000), (32, 5, null), (33, 8, 10000)) v (n, g, p)
 where t.id = ('00000000-0000-0000-0000-0000000036' || v.n)::uuid;

select public._como('admin');
set local role authenticated;
create temp table _cp as select public.cobro_pendiente(desde, hasta, obra) j from _cc;
select public._afirmar((select jsonb_array_length(j -> 'renglones') = 3 and (j ->> 'siguiente')::int = 1 and (j ->> 'primera')::boolean from _cp),
  'por cobrar: un renglón de horas y uno por recorrido, aunque lo hayan escrito distinto');
select public._afirmar((select (j -> 'renglones' -> 0 ->> 'cantidad')::numeric = 14.5 and (j -> 'renglones' -> 0 ->> 'valor_unitario')::numeric = 150000
                               and (j -> 'renglones' -> 0 ->> 'standby')::int = 1 from _cp),
  'las horas salen con el valor hora de la máquina y dicen cuántos días fueron de standby');
select public._afirmar((select j -> 'renglones' -> 1 ->> 'origen' = 'ARROYO HONDO' and j -> 'renglones' -> 1 ->> 'destino' = 'ACOPIO'
                               and (j -> 'renglones' -> 1 ->> 'cantidad')::int = 2 and j -> 'renglones' -> 1 ->> 'valor_unitario' is null
                               and j -> 'renglones' -> 2 ->> 'origen' = 'SIN DATO' from _cp),
  'los viajes se agrupan por origen y destino, sin valor hasta que ella lo ponga');

select public.crear_cuenta_cobro(public._cuenta('01', jsonb_build_array(
  (select j -> 'renglones' -> 0 from _cp),
  (select (j -> 'renglones' -> 1) || '{"valor_unitario": 250000}' from _cp),
  '{"tipo": "otro", "descripcion": "Día de standby", "cantidad": 1, "valor_unitario": 300000}'::jsonb)));
select public._afirmar((select numero = 41 and cobrar_a = 'Consorcio Vial' and total = 2175000 + 500000 + 300000
                               and jsonb_array_length(renglones -> 0 -> 'detalle') = 3 and combustible ? 'galones'
                          from public.cuentas_cobro),
  'la cuenta queda con su número, el total que suma el servidor y el detalle de cada reporte');
select public.crear_cuenta_cobro(public._cuenta('01', '[]'));
select public._afirmar((select count(*) = 1 from public.cuentas_cobro), 'reenviar la misma cuenta no la duplica');
select public._afirmar((select count(*) = 5 from (select 1 from public.reportes_diarios where cuenta_id is not null
                                                  union all select 1 from public.viajes_material where cuenta_id is not null) x),
  'sus reportes quedan marcados como cobrados');
select public._afirmar((select valor = 250000 from public.tarifas_viaje where origen = 'ARROYO HONDO' and destino = 'ACOPIO'),
  'el valor del recorrido se recuerda para la próxima');
select public._afirmar((select jsonb_array_length(public.cobro_pendiente(desde, hasta, obra) -> 'renglones') = 3
                               and public.cobro_pendiente(desde, hasta, obra) -> 'en_otras_cuentas'
                                   = '[{"id": "00000000-0000-0000-0000-000000003701", "numero": 41, "reportes": 5}]' from _cc),
  'lo cobrado se puede volver a cobrar, y se dice en qué cuenta va');
do $$ begin
  perform public.crear_cuenta_cobro(public._cuenta('02', (select jsonb_build_array(r, r) from (select (j -> 'renglones' -> 2) || '{"valor_unitario": 1}' r from _cp) x)));
  raise exception 'FALLÓ: un reporte en dos renglones';
exception when others then
  perform public._afirmar(sqlerrm like 'Hay un reporte repetido%', 'ni dentro de la misma cuenta');
end $$;
do $$ begin
  perform public.crear_cuenta_cobro(public._cuenta('02', jsonb_build_array((select (j -> 'renglones' -> 2) || '{"valor_unitario": 1, "cantidad": 9}' from _cp))));
  raise exception 'FALLÓ: cantidad inventada';
exception when others then
  perform public._afirmar(sqlerrm like 'Los reportes cambiaron%', 'la cantidad la cuenta el servidor, no el panel');
end $$;
do $$ begin
  perform public.corregir_reporte('reportes_diarios', '00000000-0000-0000-0000-000000003611', '{"lectura_final": 120}', 'Lectura mal');
  raise exception 'FALLÓ: se corrigió un reporte cobrado';
exception when others then
  perform public._afirmar(sqlerrm like '%cuenta de cobro N.º 41%', 'lo cobrado no se corrige sin anular la cuenta');
end $$;
select public.corregir_reporte('reportes_diarios', '00000000-0000-0000-0000-000000003611', '{"recibo": "3611-B"}', 'Número corregido');
do $$ begin
  update public.cuentas_cobro set total = 0;
  raise exception 'FALLÓ: se editó una cuenta cerrada';
exception when insufficient_privilege then
  perform public._afirmar(true, 'una cuenta cerrada no se edita');
end $$;
-- Se escoge uno por uno: un control de tres, y dos tanqueos con precios distintos.
select public._afirmar((select jsonb_array_length(j -> 'tanqueos') = 2 and jsonb_array_length(j -> 'tanqueos' -> 0 -> 'detalle') = 3
                               and (j -> 'tanqueos' -> 0 -> 'detalle' -> 0 ->> 'valor')::numeric = 105000
                               and j -> 'tanqueos' -> 1 ->> 'codigo' is null and jsonb_array_length(j -> 'renglones' -> 0 -> 'detalle') = 3 from _cp),
  'los tanqueos salen aparte, por máquina y Bodega, y cada renglón trae sus reportes');
do $$ begin
  perform public.crear_cuenta_cobro(public._cuenta('02', jsonb_build_array(public._combustible(1, '30', '31'))));
  raise exception 'FALLÓ: valor de combustible inventado';
exception when others then
  perform public._afirmar(sqlerrm like 'Los tanqueos cambiaron%', 'el valor del combustible lo suma el servidor');
end $$;
do $$ begin
  perform public.crear_cuenta_cobro(public._cuenta('02', jsonb_build_array(public._combustible(325000, '30', '31', '32'))));
  raise exception 'FALLÓ: se cobró un tanqueo sin precio';
exception when others then
  perform public._afirmar(sqlerrm like 'Los tanqueos cambiaron%', 'un tanqueo sin precio no se cobra');
end $$;
savepoint escoger;
select public.crear_cuenta_cobro(public._cuenta('08', jsonb_build_array(
  (select (j -> 'renglones' -> 0) || jsonb_build_object('cantidad', 8.5, 'ids', '["00000000-0000-0000-0000-000000003611"]'::jsonb) from _cp),
  public._combustible(325000, '30', '31'),
  '{"tipo": "combustible", "equipo_id": null, "cantidad": 8, "valor": 80000, "ids": ["00000000-0000-0000-0000-000000003633"]}'::jsonb)));
select public._afirmar((select total = 8.5 * 150000 + 325000 + 80000 and cardinality(reportes) = 4
                               and jsonb_typeof(renglones -> 1 -> 'valor_unitario') = 'null' and (renglones -> 2 ->> 'valor_unitario')::numeric = 10000
                               and renglones -> 2 ->> 'descripcion' = 'Combustible para Bodega'
                          from public.cuentas_cobro where numero = 42)
                   and (select public.cobro_pendiente(desde, hasta, obra) -> 'tanqueos' -> 0 -> 'detalle' -> 0 -> 'cuentas' = '[42]' from _cc),
  'solo se cobra lo marcado, y los tanqueos suman con su valor');
select public.corregir_reporte('tanqueos', '00000000-0000-0000-0000-000000003630', '{"pagado_hyn": true}', 'Lo pagó H&N');
do $$ begin
  perform public.corregir_reporte('tanqueos', '00000000-0000-0000-0000-000000003630', '{"galones": 12}', 'Galones mal');
  raise exception 'FALLÓ: se corrigió un tanqueo cobrado';
exception when others then
  perform public._afirmar(sqlerrm like '%cuenta de cobro N.º 42%', 'un tanqueo cobrado no cambia de valor sin anular la cuenta');
end $$;
select public.anular_cuenta_cobro('00000000-0000-0000-0000-000000003708', 'Era una prueba');
select public.corregir_reporte('tanqueos', '00000000-0000-0000-0000-000000003630', '{"galones": 12}', 'Galones mal');
select public._afirmar((select count(*) = 0 from public.tanqueos where cuenta_id is not null), 'al anularla, los tanqueos quedan libres');
rollback to savepoint escoger;
-- Las horas también van en una segunda cuenta; la primera no las pierde.
select public.crear_cuenta_cobro(public._cuenta('09', jsonb_build_array((select j -> 'renglones' -> 0 from _cp))));
select public._afirmar((select cardinality(reportes) = 5 from public.cuentas_cobro where numero = 41)
                   and (select cardinality(reportes) = 3 and total = 2175000 from public.cuentas_cobro where numero = 42)
                   and (select jsonb_array_length(public.cobro_pendiente(desde, hasta, obra) -> 'en_otras_cuentas') = 2 from _cc),
  'el mismo reporte va en dos cuentas y ninguna lo pierde');
select public.anular_cuenta_cobro('00000000-0000-0000-0000-000000003709', 'Era una prueba');
do $$ begin
  perform public.corregir_reporte('reportes_diarios', '00000000-0000-0000-0000-000000003611', '{"lectura_final": 120}', 'Lectura mal');
  raise exception 'FALLÓ: se corrigió un reporte que sigue en otra cuenta';
exception when others then
  perform public._afirmar(sqlerrm like '%cuenta de cobro N.º 41%', 'al anular la segunda, sigue protegido por la primera');
end $$;
select public.anular_cuenta_cobro('00000000-0000-0000-0000-000000003701', 'Faltó un viaje');
select public._afirmar((select jsonb_array_length(public.cobro_pendiente(desde, hasta, obra) -> 'renglones') = 3
                               and (public.cobro_pendiente(desde, hasta, obra) ->> 'siguiente')::int = 43
                               and public.cobro_pendiente(desde, hasta, obra) -> 'en_otras_cuentas' = '[]' from _cc)
                   and (select count(*) = 0 from public.reportes_diarios where cuenta_id is not null),
  'al anularla sus reportes quedan libres y el número no se repite');
select public._afirmar((select (public.cobro_pendiente(desde, hasta, obra) -> 'renglones' -> 1 ->> 'valor_unitario')::numeric = 250000 from _cc),
  'el próximo cobro del recorrido ya trae su valor');
reset role;
update public.viajes_material set cantera = ' obra ', punto_descargue = 'Botadero' where id = '00000000-0000-0000-0000-000000003622';
select public._como('admin');
set local role authenticated;
select public._afirmar((select bool_or(r ->> 'origen' = 'OBRA ' || public.lugar_normal(o.nombre) and r ->> 'destino' = 'BOTADERO')
                          from _cc c join public.obras o on o.id = c.obra,
                               jsonb_array_elements(public.cobro_pendiente(c.desde, c.hasta, c.obra) -> 'renglones') r),
  'si el origen dice Obra, en la cuenta sale el nombre de esa obra');
reset role;
select public._como('op1');
set local role authenticated;
select public._afirmar((select count(*) = 0 from public.cuentas_cobro) and (select count(*) = 0 from public.tarifas_viaje),
  'un operador no ve cuentas ni tarifas');
do $$ begin
  perform public.cobro_pendiente(current_date, current_date, gen_random_uuid());
  raise exception 'FALLÓ: un operador vio lo que se cobra';
exception when insufficient_privilege then
  perform public._afirmar(true, 'ni lo que falta por cobrar');
end $$;
reset role;

-- HU-37: el control diario lo firman el operario y el representante de la obra.
select public._como('op1');
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en,
                                     representante_nombre, representante_cedula, representante_firmado_en)
values ('00000000-0000-0000-0000-000000003701', auth.uid(), public._eq('EXC-01'), current_date, 9000, now() - interval '40 days', '  Ing. Mejía ', ' 123 ', now() + interval '1 day'),
       ('00000000-0000-0000-0000-000000003702', auth.uid(), public._eq('EXC-01'), current_date, 9008, now() - interval '39 days', '', null, null),
       ('00000000-0000-0000-0000-000000003703', auth.uid(), public._eq('EXC-01'), current_date, 9016, now() - interval '38 days', ' ', null, now());
select public._afirmar((select representante_nombre = 'Ing. Mejía' and representante_cedula = '123' and representante_firmado_en <= now()
                          from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003701'),
  'el control diario llega firmado por el representante de la obra');
select public._afirmar((select representante_nombre is null from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003702')
                   and (select representante_nombre = 'Sin nombre' from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003703'),
  'sin firma, o con firma sin nombre, el control diario entra igual');
select public._afirmar((select jsonb_path_exists(d, '$.firmas_pendientes[*] ? (@.client_id == "00000000-0000-0000-0000-000000003702")')
                           and not jsonb_path_exists(d, '$.firmas_pendientes[*] ? (@.client_id == "00000000-0000-0000-0000-000000003701")')
                          from public.datos_campo() d),
  'el celular recibe solo los controles sin firma de la obra');
select public._afirmar(public.firmar_por_obra(jsonb_build_object('client_id', '00000000-0000-0000-0000-000000003710', 'nombre', 'Otra persona',
    'cedula', '', 'firmado_en', now(), 'reportes', jsonb_build_array('00000000-0000-0000-0000-000000003701', '00000000-0000-0000-0000-000000003702',
    '00000000-0000-0000-0000-000000003704'))) = '{"duplicado": false, "firmados": 1}',
  'firmar varios días de una vez no reemplaza una firma que ya estaba');
select public._afirmar((public.firmar_por_obra('{"client_id": "00000000-0000-0000-0000-000000003710", "nombre": "X", "reportes": []}') ->> 'duplicado')::boolean,
  'reenviar la misma firma no la duplica');
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-000000003704', auth.uid(), public._eq('EXC-01'), current_date, 9024, now() - interval '37 days');
select public._afirmar((select representante_nombre = 'Otra persona' and representante_cedula is null
                          from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003704'),
  'un control que llega después de su firma queda firmado');
do $$ begin
  insert into public.firmas_obra (client_id, operador_id, nombre, firmado_en, reportes) values (gen_random_uuid(), auth.uid(), 'x', now(), '{}');
  raise exception 'FALLÓ: se escribió directo en firmas_obra';
exception when insufficient_privilege then
  perform public._afirmar(true, 'la firma de la obra solo entra por firmar_por_obra');
end $$;
reset role;
select public._como('op2');
set local role authenticated;
select public.firmar_por_obra('{"client_id": "00000000-0000-0000-0000-000000003711", "nombre": "Intruso", "reportes": ["00000000-0000-0000-0000-000000003705"]}');
select public._afirmar((select count(*) = 0 from public.firmas_obra where operador_id <> auth.uid()), 'un operador no ve las firmas de otro');
reset role;
select public._como('op1');
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-000000003705', auth.uid(), public._eq('EXC-01'), current_date, 9032, now() - interval '36 days');
select public._afirmar((select representante_firmado_en is null from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003705'),
  'nadie firma los controles de otra persona');
reset role;
select public._como('admin');
set local role authenticated;
create temp table _antes as select (public.tablero_hoy() -> 'firma_pendientes' ->> 'total')::int as n;
select public.firmar_reportes_diarios(array(select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003705'));
select public._afirmar((select (public.tablero_hoy() -> 'firma_pendientes' ->> 'total')::int = n
                               and n = (select count(*) from public.reportes_diarios where representante_firmado_en is null and estado <> 'anulado') from _antes),
  'la firma de la administradora ya no cuenta: Hoy espera la del representante');
select public._afirmar((select bool_or(c.motivo = 'Firma del representante de la obra')
                          from public.reportes_diarios r, public.cambios_reporte('reportes_diarios', r.id) c
                         where r.client_id = '00000000-0000-0000-0000-000000003702'),
  'la firma hecha después queda en el historial del reporte');
select public._afirmar((select sum((x ->> 'controles_sin_firma')::int) = (select count(*) from public.reportes_diarios
                                 where representante_firmado_en is null and estado <> 'anulado' and fecha between current_date - 45 and current_date)
                          from jsonb_array_elements(public.ejecutar_resumen('r6_disciplina_vobo', current_date - 45, current_date)) x),
  'R6 cuenta los controles sin la firma del representante');
reset role;
-- HU-38: número propio y horas de standby ---------------------------------------------------
select public._como('op1');
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en, hubo_standby, horas_standby, numero)
values ('00000000-0000-0000-0000-000000003801', auth.uid(), public._eq('EXC-01'), current_date, 9100, now() - interval '36 days', true, 2.5, 1),
       ('00000000-0000-0000-0000-000000003802', auth.uid(), public._eq('EXC-01'), current_date, 9101, now() - interval '35 days', true, 300, null),
       ('00000000-0000-0000-0000-000000003803', auth.uid(), public._eq('EXC-01'), current_date, 9102, now() - interval '34 days', false, 4, null);
create temp table _num as select client_id, numero from public.reportes_diarios where client_id::text like '%0000000380_';
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-000000003801', auth.uid(), public._eq('EXC-01'), current_date, 9100, now() - interval '36 days')
on conflict (client_id) do nothing;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-000000003804', auth.uid(), public._eq('EXC-01'), current_date, 9103, now() - interval '33 days');
select public._afirmar((select max(numero) - min(numero) = 3 and count(distinct numero) = 4 and min(numero) > 1 from public.reportes_diarios
                         where client_id::text like '%0000000380_'),
  'cada control recibe un número seguido, el celular no lo elige y reenviar no gasta números');
select public._afirmar((select bool_and(case right(client_id::text, 1) when '1' then horas_standby = 2.5
                                          when '2' then horas_standby is null and estado = 'a_revisar' and motivo_revision like '%horas de standby: 300%'
                                          else horas_standby is null end)
                          from public.reportes_diarios where client_id in (select client_id from _num)),
  'las horas de standby se guardan; un valor imposible llega a revisar');
reset role;
select public._como('admin');
set local role authenticated;
update public.reportes_diarios set numero = 999999 where client_id = '00000000-0000-0000-0000-000000003801';
select public.corregir_reporte('reportes_diarios', (select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003801'),
                               '{"horas_standby": 3}', 'Eran tres');
select public._afirmar((select r.numero = n.numero and r.horas_standby = 3 from public.reportes_diarios r join _num n using (client_id)
                         where client_id = '00000000-0000-0000-0000-000000003801'),
  'el número no cambia aunque el reporte se corrija');
do $$ begin
  perform public.corregir_reporte('reportes_diarios', (select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003801'),
                                  '{"horas_standby": 30}', 'x');
  raise exception 'FALLÓ: dejó corregir a más de 24 horas de standby';
exception when raise_exception then
  if sqlerrm like 'FALLÓ%' then raise; end if;
end $$;
select public.corregir_reporte('reportes_diarios', (select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003801'),
                               '{"hubo_standby": false}', 'No hubo');
reset role;
select public._afirmar((select horas_standby is null from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000003801')
                   and not exists (select 1 from public.viajes_material where numero is null)
                   and (select count(*) = count(distinct numero) from public.tanqueos)
                   and (select bool_and(numero is not null) from public.viajes_por_cobrar),
  'sin standby no quedan horas, y viajes y tanqueos también tienen número');
-- El mecánico: preoperacional de su máquina, y tanqueo solo con permiso ---------------------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000e0', 'mec@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values
  ('00000000-0000-0000-0000-0000000000e0', 'mec', 'Mecánico Uno', 'mecanico');
insert into public.equipos (codigo, tipo) select 'EXC-97', tipo from public.equipos where codigo = 'EXC-01';
select public._como('admin');
select public.ubicar_equipo(public._eq('EXC-97'), (select id from public.obras where nombre like 'Obra piloto%'));
select public.cambiar_operador(public._eq('EXC-97'), '00000000-0000-0000-0000-0000000000e0', now() - interval '1 hour');
select public._afirmar(exists (select 1 from jsonb_array_elements(public.tablero_hoy() -> 'sin_preoperacional') x where x ->> 'equipo' = 'EXC-97')
                   and not exists (select 1 from jsonb_array_elements(public.tablero_hoy() -> 'sin_control_diario') x where x ->> 'equipo' = 'EXC-97'),
  'mecánico: se le espera el preoperacional, no el control diario');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e0', true);
set local role authenticated;
select public._afirmar((select jsonb_array_length(d -> 'plantilla' -> 'items') > 0 and (d ->> 'tanquea')::boolean = false
                               and jsonb_typeof(d -> 'actividades') = 'null' and jsonb_typeof(d -> 'materiales') = 'null'
                          from public.datos_campo() d),
  'mecánico: recibe la plantilla de su máquina y sin permiso no tanquea');
select public._afirmar((select r ->> 'concepto' = 'APTO' and r ->> 'estado' = 'enviado'
                          from public.enviar_preoperacional(public._preop('EXC-97', '{}')) r),
  'mecánico: envía el preoperacional');
do $$ begin
  insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
  values (gen_random_uuid(), auth.uid(), public._eq('EXC-97'), current_date, 10, now());
  raise exception 'FALLÓ: el mecánico envió un control diario';
exception when insufficient_privilege then raise notice 'ok  mecánico: no hace control diario';
end $$;
do $$ begin
  insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, combustible, galones, precio_galon, ciudad, capturado_en)
  values (gen_random_uuid(), auth.uid(), public._eq('EXC-97'), current_date, 'ACPM', 5, 10000, 'Cartagena', now());
  raise exception 'FALLÓ: el mecánico tanqueó sin permiso';
exception when insufficient_privilege then raise notice 'ok  mecánico: sin permiso no tanquea';
end $$;
reset role;
select public._como('admin');
insert into public.permisos_tanqueo (perfil_id, equipo_id, desde)
values ('00000000-0000-0000-0000-0000000000e0', public._eq('EXC-97'), now() - interval '1 hour');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e0', true);
set local role authenticated;
insert into public.tanqueos (client_id, despachado_por, equipo_id, fecha, lectura, combustible, galones, precio_galon, ciudad, entregado_a_nombre, capturado_en)
values ('00000000-0000-0000-0000-0000000097a1', auth.uid(), public._eq('EXC-97'), current_date, 10, 'ACPM', 5, 10000, 'Cartagena', 'Otro', now());
select public._afirmar((select (public.datos_campo() ->> 'tanquea')::boolean)
                   and (select estado = 'enviado' from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000097a1'),
  'mecánico: con permiso de la administradora tanquea esa máquina');
reset role;
-- Controles que hace la administradora (temporal): EXC-96 con un control hace 5 días y otro hace 2.
select public._como('admin');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000f0', 'op96@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values ('00000000-0000-0000-0000-0000000000f0', 'op96', 'Operador 96', 'operador');
insert into public.equipos (codigo, tipo, lectura_base) select 'EXC-96', tipo, 100 from public.equipos where codigo = 'EXC-01';
insert into public.obras (id, nombre) values ('00000000-0000-0000-0000-0000000b0096', 'Obra 96');
insert into public.asignaciones (perfil_id, equipo_id, obra_id, desde)
select '00000000-0000-0000-0000-0000000000f0', public._eq('EXC-96'), '00000000-0000-0000-0000-0000000b0096'::uuid, now() - interval '20 days';
create function public._control(p_dias int, p_final numeric, p_id uuid default gen_random_uuid()) returns uuid language sql as $$
  select public.crear_control_admin(jsonb_build_object('client_id', p_id, 'equipo_id', public._eq('EXC-96'),
    'operador_id', '00000000-0000-0000-0000-0000000000f0', 'obra_id', '00000000-0000-0000-0000-0000000b0096',
    'fecha', public.fecha_local(now()) - p_dias, 'lectura_final', p_final))
$$;
grant execute on function public._control(int, numeric, uuid) to authenticated;
create function public._control_falla(p_dias int, p_final numeric, p_texto text, p_msg text) returns void language plpgsql as $$
begin
  perform public._control(p_dias, p_final);
  raise exception 'FALLÓ: %', p_msg;
exception when raise_exception then
  if sqlerrm not like p_texto then raise exception 'FALLÓ: % (%)', p_msg, sqlerrm; end if;
  raise notice 'ok  %', p_msg;
end $$;
grant execute on function public._control_falla(int, numeric, text, text) to authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f0', true);
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en, hecho_por) values
  ('00000000-0000-0000-0000-000000009605', auth.uid(), public._eq('EXC-96'), current_date, 108, now() - interval '5 days', auth.uid()),
  ('00000000-0000-0000-0000-000000009602', auth.uid(), public._eq('EXC-96'), current_date, 140, now() - interval '2 days', null);
select public._afirmar((select bool_and(hecho_por is null) from public.reportes_diarios where client_id::text like '%0000960_'),
  'el celular no puede decir que un control lo hizo la administradora');
do $$ begin
  perform public._control(4, 116);
  raise exception 'FALLÓ: un operador hizo un control por el panel';
exception when insufficient_privilege then raise notice 'ok  solo la administradora hace controles que faltan';
end $$;
select public._como('admin');
select public._afirmar((select trabajado = 32 and estado = 'a_revisar' from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009602'),
  'con días sin reportar, sus horas caen en el control siguiente');
select public._control_falla(4, 107, '%menor que la anterior (108)%', 'control de la administradora: no menor que la anterior');
select public._control_falla(4, 141, '%control siguiente (140)%', 'ni mayor que la del control siguiente');
select public._control_falla(5, 110, '%ya tiene control de ese día%', 'ni dos veces el mismo día');
select public._control_falla(-1, 150, '%no ha llegado%', 'ni de un día que no ha llegado');
select public._control_falla(1, 170, '%más de 24 h%', 'ni con más de 24 h');
select public._control(4, 116, '00000000-0000-0000-0000-000000009604');
select public._control(4, 116, '00000000-0000-0000-0000-000000009604');
select public._control(3, 125, '00000000-0000-0000-0000-000000009603');
select public._afirmar((select count(*) = 1 and bool_and(trabajado = 8 and estado = 'enviado' and hecho_por = auth.uid()
                               and operador_id = '00000000-0000-0000-0000-0000000000f0' and representante_firmado_en is null and numero is not null)
                          from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009604'),
  'el control queda a nombre del operador, dice quién lo hizo, sin firmas y sin repetirse');
select public._afirmar((select sum(trabajado) = 40 and max(trabajado) = 15 from public.reportes_diarios where equipo_id = public._eq('EXC-96')),
  'el control siguiente se recalcula: las horas no se cuentan dos veces');
select public._afirmar((select trabajado = 15 and estado = 'enviado' and motivo_revision is null from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009602'),
  'y ya no queda a revisar por más de 24 h');
select public._afirmar(not exists (select 1 from jsonb_array_elements(public.controles_faltantes(current_date - 6, current_date)) x
                                    where x ->> 'equipo' = 'EXC-96' and (x ->> 'fecha')::date between current_date - 5 and current_date - 2),
  'lo que ya tiene control no sale como faltante');
select public._afirmar((select count(*) from jsonb_array_elements(public.controles_faltantes(current_date - 15, current_date - 6)) x where x ->> 'equipo' = 'EXC-96')
                     = (select count(*) from generate_series(current_date - 15, current_date - 6, interval '1 day') d where extract(isodow from d) < 7),
  'los días de lunes a sábado sin control salen como faltantes');
select public.corregir_reporte('reportes_diarios', (select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009603'),
                               '{"estado": "anulado"}', 'No trabajó');
select public._afirmar((select lectura_inicial = 116 from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009602'),
  'al anular uno, sus horas vuelven al siguiente');
update public.parametros set valor = 'false' where clave = 'controles_admin';
select public._control_falla(3, 125, '%apagada%', 'apagada la opción, no se hacen más');
select public._afirmar(public.controles_faltantes(current_date - 6, current_date) is null
                   and exists (select 1 from public.reportes_diarios where hecho_por is not null),
  'y los ya hechos quedan');
update public.parametros set valor = 'true' where clave = 'controles_admin';
reset role;
insert into public.cuentas_cobro select (c).* from (select jsonb_populate_record(cc, '{"id": "00000000-0000-0000-0000-000000003796", "numero": 96}') c
  from public.cuentas_cobro cc limit 1) x;
update public.reportes_diarios set cuenta_id = '00000000-0000-0000-0000-000000003796' where client_id = '00000000-0000-0000-0000-000000009602';
set local role authenticated;
select public._control_falla(3, 125, '%cuenta de cobro N.º 96%', 'si el siguiente ya se cobró, primero se anula la cuenta');
reset role;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f0', true);
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en)
values ('00000000-0000-0000-0000-000000009633', auth.uid(), public._eq('EXC-96'), current_date, 125, now() - interval '3 days');
select public._afirmar((select count(*) = 1 from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009633')
                   and (select lectura_inicial = 116 from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000009602'),
  'el celular nunca se rechaza por eso: entra y la cuenta no cambia');
reset role;
-- HU-40: mis reportes y pedir corrección de cualquiera ------------------------------------
create temp table _suyos (rol text, tipo text, client_id uuid, fecha date);
grant all on _suyos to authenticated;
select public._como('op1');
set local role authenticated;
insert into _suyos select 'op1', x ->> 'tipo', (x ->> 'client_id')::uuid, (x ->> 'fecha')::date
  from jsonb_array_elements(public.mis_reportes()) x where x ->> 'estado' = 'enviado';
select public._afirmar((select count(*) = (select count(*) from public.reportes_diarios where operador_id = auth.uid() and fecha >= current_date - 60)
                               and bool_and(x ? 'lectura_final' and x ->> 'recibo' is not null)
                          from jsonb_array_elements(public.mis_reportes()) x where x ->> 'tipo' = 'control_diario'),
  'HU-40: el operador ve todos sus controles, también los de otros días');
reset role;

-- Firmas en Mis reportes: cuáles faltan, y ver la que se hizo en el panel.
select public._afirmar((select bool_and(jsonb_array_length(x -> 'firmas') = case x ->> 'tipo' when 'preoperacional' then 1 else 2 end)
                          from (select public._como('op1')) s, jsonb_array_elements(public.mis_reportes()) x),
  'mis reportes dice las firmas que lleva cada tipo');
do $$
declare
  v public.reportes_diarios;
  v_adj uuid := gen_random_uuid();
  v_firmas jsonb;
begin
  perform public._como('op1');
  select * into v from public.reportes_diarios
   where operador_id = auth.uid() and fecha >= current_date - 60 and not exists (
     select 1 from public.adjuntos where entidad_client_id = client_id and categoria = 'firma') limit 1;
  update public.reportes_diarios set representante_nombre = 'Ing. Prueba', representante_firmado_en = now() where id = v.id;
  select x -> 'firmas' into v_firmas from jsonb_array_elements(public.mis_reportes()) x where (x ->> 'client_id')::uuid = v.client_id;
  perform public._afirmar(v_firmas -> 1 ->> 'firmado' = 'true' and v_firmas -> 1 ->> 'nombre' = 'Ing. Prueba' and v_firmas -> 1 ->> 'adjunto_id' is null,
    'firmó la obra aunque la imagen no haya llegado');
  insert into public.adjuntos (id, entidad, entidad_client_id, categoria, orden, proveedor, ruta_storage, mime, subido_por)
  values (v_adj, 'reporte_diario', v.client_id, 'firma', 2, 'supabase', 'prueba/firma.png', 'image/png',
          (select id from public.perfiles where rol = 'admin' limit 1));
  select x -> 'firmas' into v_firmas from jsonb_array_elements(public.mis_reportes()) x where (x ->> 'client_id')::uuid = v.client_id;
  perform public._afirmar((v_firmas -> 1 ->> 'adjunto_id')::uuid = v_adj, 'mis reportes trae la imagen de la firma');
  set local role authenticated;
  perform public._afirmar(exists (select 1 from public.adjuntos where id = v_adj), 'el operador ve la firma que se hizo en el panel');
  reset role;
  perform public._como('op2');
  set local role authenticated;
  perform public._afirmar(not exists (select 1 from public.adjuntos where id = v_adj), 'otro operador no ve esa firma');
  reset role;
  delete from public.adjuntos where id = v_adj;
  update public.reportes_diarios set representante_nombre = v.representante_nombre, representante_firmado_en = v.representante_firmado_en where id = v.id;
end $$;
select public._como('volq');
set local role authenticated;
insert into _suyos select 'volq', x ->> 'tipo', (x ->> 'client_id')::uuid, (x ->> 'fecha')::date
  from jsonb_array_elements(public.mis_reportes()) x where x ->> 'estado' <> 'anulado';
reset role;
select public._como('comb');
set local role authenticated;
insert into _suyos select 'comb', x ->> 'tipo', (x ->> 'client_id')::uuid, (x ->> 'fecha')::date
  from jsonb_array_elements(public.mis_reportes()) x where x ->> 'estado' <> 'anulado';
do $$ begin
  perform public.pedir_correccion_de('control_diario', (select client_id from _suyos where tipo = 'control_diario' limit 1), 'No es mío pero lo intento');
  raise exception 'FALLÓ: pidió corrección de un reporte ajeno';
exception when insufficient_privilege then
  perform public._afirmar(true, 'nadie pide corrección de lo de otro');
end $$;
do $$ begin
  perform public.correcciones_pedidas();
  raise exception 'FALLÓ: un encargado vio los pedidos de todos';
exception when insufficient_privilege then
  perform public._afirmar(true, 'los pedidos de todos solo los ve la administradora');
end $$;
reset role;
select public._afirmar((select count(distinct tipo) = 4 from _suyos), 'mis reportes trae los cuatro tipos');
create temp table _pedidos as select distinct on (tipo) * from _suyos order by tipo, fecha;
grant all on _pedidos to authenticated;
do $$
declare
  p record;
begin
  for p in select * from _pedidos loop
    perform public._como(p.rol);
    set local role authenticated;
    perform public.pedir_correccion_de(p.tipo, p.client_id, ' Quedó mal el dato ');
    perform public._afirmar((select x ->> 'estado' = 'a_revisar' and x ->> 'nota_correccion' = 'Quedó mal el dato'
                               from jsonb_array_elements(public.mis_reportes()) x where (x ->> 'client_id')::uuid = p.client_id),
      'pide la corrección de su ' || p.tipo || ' del ' || p.fecha);
    reset role;
  end loop;
end $$;
do $$ begin
  perform public._como((select rol from _pedidos where tipo = 'viaje'));
  perform public.pedir_correccion_de('viaje', (select client_id from _pedidos where tipo = 'viaje'), 'no');
  raise exception 'FALLÓ: aceptó una nota vacía';
exception when others then
  perform public._afirmar(sqlerrm like '%qué hay que corregir%', 'la nota es obligatoria');
end $$;
select public._como('admin');
set local role authenticated;
select public._afirmar((select count(*) = 4 and count(distinct x ->> 'tipo') = 4 and bool_and(x ->> 'persona' is not null)
                          from jsonb_array_elements(public.correcciones_pedidas()) x where x ->> 'nota' = 'Quedó mal el dato'),
  'la administradora ve los pedidos de todos los tipos');
select public.corregir_reporte('preoperacionales', (select x ->> 'id' from jsonb_array_elements(public.correcciones_pedidas()) x
    where x ->> 'tipo' = 'preoperacional' and x ->> 'nota' = 'Quedó mal el dato')::uuid, '{"estado": "enviado", "motivo_revision": null}', 'Ya se revisó');
select public._afirmar((select count(*) = 0 from jsonb_array_elements(public.correcciones_pedidas()) x
                         where x ->> 'tipo' = 'preoperacional' and x ->> 'nota' = 'Quedó mal el dato'),
  'al darlo por revisado sale de la lista');
reset role;
update public.viajes_material set cuenta_id = '00000000-0000-0000-0000-000000003796'
 where client_id = (select client_id from _pedidos where tipo = 'viaje');
do $$ begin
  update public.viajes_material set m3 = m3 + 1 where client_id = (select client_id from _pedidos where tipo = 'viaje');
  raise exception 'FALLÓ: cambió los m³ de un viaje cobrado';
exception when others then
  perform public._afirmar(sqlerrm like '%cuenta de cobro N.º 96%', 'los m³ de un viaje cobrado no cambian sin anular la cuenta');
end $$;
-- Firmar en la pantalla del panel ---------------------------------------------------------
select public._como('op1');
set local role authenticated;
insert into public.reportes_diarios (client_id, operador_id, equipo_id, fecha, lectura_final, capturado_en, operario_firmado_en, firma_operario_panel_por)
values ('00000000-0000-0000-0000-000000004001', auth.uid(), public._eq('EXC-01'), current_date, 9040, now() - interval '35 days', now(), auth.uid());
select public._afirmar((select operario_firmado_en is null and firma_operario_panel_por is null from public.reportes_diarios
                         where client_id = '00000000-0000-0000-0000-000000004001'), 'un celular no puede decir que se firmó en el panel');
do $$ begin
  perform public.firmar_en_panel((select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000004001'), 'operario');
  raise exception 'FALLÓ: un operador usó la firma del panel';
exception when insufficient_privilege then
  perform public._afirmar(true, 'la firma en el panel solo sale con la sesión de la administradora');
end $$;
reset role;
select public._como('admin');
do $$
declare
  v uuid := (select id from public.reportes_diarios where client_id = '00000000-0000-0000-0000-000000004001');
begin
  begin
    perform public.firmar_en_panel(v, 'obra', 'Ing. Mejía', '123');
    raise exception 'FALLÓ: firmó sin imagen';
  exception when others then perform public._afirmar(sqlerrm like 'La firma no se guardó%', 'sin imagen no hay firma'); end;
  insert into public.adjuntos (entidad, entidad_client_id, categoria, orden, proveedor, ruta_storage, subido_por)
  select 'reporte_diario', '00000000-0000-0000-0000-000000004001', 'firma', o, 'supabase', 'x/' || o, auth.uid() from generate_series(1, 2) o;
  begin
    perform public.firmar_en_panel(v, 'obra', 'Ing. Mejía', ' ');
    raise exception 'FALLÓ: firmó la obra sin cédula';
  exception when others then perform public._afirmar(sqlerrm like 'Escriba el nombre y la cédula%', 'la obra firma con nombre y cédula'); end;
  set local role authenticated;
  perform public.firmar_en_panel(v, 'operario');
  perform public.firmar_en_panel(v, 'obra', ' Ing. Mejía ', '123');
  reset role;
  begin
    perform public.firmar_en_panel(v, 'obra', 'Otro', '9');
    raise exception 'FALLÓ: reemplazó una firma';
  exception when others then perform public._afirmar(sqlerrm like '%ya tiene esa firma', 'una firma no se reemplaza'); end;
  perform public._afirmar((select operario_firmado_en is not null and firma_operario_panel_por = auth.uid() and firma_obra_panel_por = auth.uid()
                                  and representante_nombre = 'Ing. Mejía' and representante_firmado_en is not null
                             from public.reportes_diarios where id = v), 'queda quién firmó por la obra, cuándo y con qué usuario abierto');
  perform public._afirmar((select count(*) = 2 from public.cambios_reporte('reportes_diarios', v) where motivo = 'Firma en la pantalla del panel'),
    'las dos firmas del panel quedan en el historial');
end $$;
-- HU-41: novedades que reporta la persona de campo -------------------------------------------
reset role;
insert into public.equipos (codigo, tipo, unidad, estado_manual) select 'EXC-41', tipo, unidad, 'operativo' from public.equipos where codigo = 'EXC-01';
select public._como('admin');
select public.asignar('00000000-0000-0000-0000-000000000002', (select id from public.obras where activa order by nombre limit 1),
                      public._eq('EXC-41'), now() - interval '2 hours');
select public._como('op2');
set local role authenticated;
create temp table _nov as select public.reportar_novedad(jsonb_build_object('client_id', '00000000-0000-0000-0000-000000005001',
  'equipo_id', public._eq('EXC-01'), 'tipo', 'dano', 'descripcion', ' Se rompió una manguera ', 'capturado_en', now() - interval '1 hour')) r;
select public._afirmar((public.reportar_novedad('{"client_id": "00000000-0000-0000-0000-000000005001", "tipo": "dano", "descripcion": "otra"}') ->> 'duplicado')::boolean,
  'reenviar una novedad no duplica');
select public.reportar_novedad(jsonb_build_object('client_id', '00000000-0000-0000-0000-000000005002', 'tipo', 'raro', 'descripcion', '  ',
  'capturado_en', now() + interval '3 days'));
select public._afirmar(jsonb_array_length(public.mis_novedades() -> 'novedades') = 2 and public.mis_novedades() ->> 'bloqueo' is null,
  'la persona ve sus novedades y reportar no bloquea');
select public._afirmar((select count(*) = 0 from public.novedades), 'la persona de campo no lee la tabla directamente');
do $$ begin
  perform public.bloquear_por_novedad((select (r ->> 'id')::uuid from _nov));
  raise exception 'FALLÓ: un operador bloqueó';
exception when insufficient_privilege then perform public._afirmar(true, 'solo la administradora bloquea'); end $$;
do $$ begin
  perform public.resolver_novedad((select (r ->> 'id')::uuid from _nov), 'descartada', 'no');
  raise exception 'FALLÓ: un operador descartó';
exception when insufficient_privilege then perform public._afirmar(true, 'solo la administradora resuelve o descarta'); end $$;
select public._como('op1');
do $$ begin
  perform public.reportar_novedad('{"client_id": "00000000-0000-0000-0000-000000005001", "descripcion": "x"}');
  raise exception 'FALLÓ: usó la novedad de otro';
exception when insufficient_privilege then perform public._afirmar(true, 'nadie reenvía la novedad de otra persona'); end $$;
select public._afirmar(public.mis_novedades() -> 'novedades' = '[]', 'nadie ve las novedades de otra persona');
reset role;
select public._afirmar((select equipo_id = public._eq('EXC-41') and descripcion = 'Se rompió una manguera' and not critico and vence_en is null
                               and obra_id is not null and reportada_por = '00000000-0000-0000-0000-000000000002'
                          from public.novedades where client_id = '00000000-0000-0000-0000-000000005001'),
  'la máquina, la obra y la persona las pone el servidor');
select public._afirmar((select descripcion = 'Sin descripción' and tipo = 'inconveniente' and abierta_en <= now()
                          from public.novedades where client_id = '00000000-0000-0000-0000-000000005002'),
  'una novedad incompleta o con la hora adelantada también entra');
select public._afirmar((select count(*) = 2 from public.alertas where tipo = 'novedad_campo' and equipo_id = public._eq('EXC-41') and vista_en is null),
  'cada novedad avisa una sola vez');
select public.recalcular_estado_equipo(public._eq('EXC-41'));
select public._afirmar((select estado = 'operativo' from public.equipos where codigo = 'EXC-41'), 'reportar no cambia el estado de la máquina');
select public._como('admin');
set local role authenticated;
select public._afirmar(exists (select 1 from jsonb_array_elements(public.tablero_hoy() -> 'novedades' -> 'lista') x where x ->> 'item' = 'Se rompió una manguera'),
  'el tablero de hoy muestra las de campo');
reset role;
select public._afirmar(exists (select 1 from public.resumen_r2_novedades_abiertas(current_date, current_date, 1) where tipo = 'Reportada en campo'),
  'el resumen de novedades abiertas también');
set local role authenticated;
do $$
declare
  v uuid := (select (r ->> 'id')::uuid from _nov);
  w uuid := (select id from public.novedades where client_id = '00000000-0000-0000-0000-000000005002');
begin
  begin
    perform public.resolver_novedad(w, 'descartada', '  ');
    raise exception 'FALLÓ: descartó sin motivo';
  exception when others then perform public._afirmar(sqlerrm like 'Escriba qué se hizo%', 'descartar pide el motivo'); end;
  perform public.resolver_novedad(w, 'descartada', ' Era una prueba ');
  perform public._afirmar((select estado = 'cerrada' and cierre = 'descartada' and nota_cierre = 'Era una prueba' and cerrada_por = auth.uid()
                             from public.novedades where id = w), 'descartar no borra: queda con motivo y quién');
  perform public._afirmar((select vista_en is not null from public.alertas where novedad_id = w), 'al decidir, la alerta queda vista');
  begin
    perform public.resolver_novedad(w, 'resuelta', 'otra vez');
    raise exception 'FALLÓ: cerró dos veces';
  exception when others then perform public._afirmar(sqlerrm like '%ya cerrada', 'una cerrada no se vuelve a cerrar'); end;
  perform public.bloquear_por_novedad(v);
  perform public._afirmar((select estado = 'no_apto' from public.equipos where codigo = 'EXC-41'), 'bloquear deja la máquina No apta');
  begin
    perform public.resolver_novedad(v, 'descartada', 'no era nada');
    raise exception 'FALLÓ: descartó una bloqueada';
  exception when others then perform public._afirmar(sqlerrm like '%bloqueada: libérela%', 'una bloqueada solo se libera con orden de trabajo'); end;
end $$;
select public._como('op2');
select public._afirmar(public.mis_novedades() -> 'bloqueo' ->> 'motivo' = 'Se rompió una manguera'
                       and public.mis_novedades() -> 'novedades' @> '[{"resultado": "bloqueada"}, {"resultado": "descartada", "nota_cierre": "Era una prueba"}]',
  'la persona ve el bloqueo y qué decidió la administradora');
select public._como('admin');
select public._afirmar(public.liberar_equipo(public._eq('EXC-41'), 'OT-41', 'Mecánico') = 1, 'se libera como cualquier No apto');
select public._afirmar((select estado = 'operativo' from public.equipos where codigo = 'EXC-41')
                       and (select cierre = 'corregida' and orden_trabajo = 'OT-41' from public.novedades where client_id = '00000000-0000-0000-0000-000000005001'),
  'liberada: la máquina vuelve a operar y la novedad queda en el registro');
select public._como('op2');
select public._afirmar(public.mis_novedades() ->> 'bloqueo' is null, 'la persona deja de ver el bloqueo');
select public._como('admin');
do $$ begin
  perform public.resolver_novedad((select id from public.novedades where origen = 'preoperacional' and estado = 'abierta' limit 1), 'descartada', 'x');
  raise exception 'FALLÓ: descartó una del preoperacional';
exception when others then
  perform public._afirmar(sqlerrm like '%orden de trabajo' or sqlerrm like '%inexistente%', 'una del preoperacional no se descarta'); end $$;
reset role;

-- Viajes y tanqueos que crea la administradora: VOL-95 y Bodega, en la Obra 95.
reset role;
select public._como('admin');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000f5', 'cond95@hyn.local'), ('00000000-0000-0000-0000-0000000000f6', 'comb95@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values
  ('00000000-0000-0000-0000-0000000000f5', 'cond95', 'Conductor 95', 'volquetero'),
  ('00000000-0000-0000-0000-0000000000f6', 'comb95', 'Encargado 95', 'combustible');
insert into public.equipos (codigo, tipo, unidad) values ('VOL-95', 'VOLQUETA', 'km');
insert into public.obras (id, nombre) values ('00000000-0000-0000-0000-0000000b0095', 'Obra 95');
insert into public.asignaciones (perfil_id, equipo_id, obra_id, desde) values
  ('00000000-0000-0000-0000-0000000000f5', public._eq('VOL-95'), '00000000-0000-0000-0000-0000000b0095', now() - interval '20 days'),
  ('00000000-0000-0000-0000-0000000000f6', null, '00000000-0000-0000-0000-0000000b0095', now() - interval '20 days');
create function public._viaje(p_id uuid, p_mas jsonb default '{}') returns uuid language sql as $$
  select public.crear_viaje_admin(jsonb_build_object('client_id', p_id, 'equipo_id', public._eq('VOL-95'),
    'conductor_id', '00000000-0000-0000-0000-0000000000f5', 'obra_id', '00000000-0000-0000-0000-0000000b0095',
    'fecha', public.fecha_local(now()) - 3, 'material_otro', 'Recebo', 'm3', 7, 'receptor_nombre', 'Pedro') || p_mas)
$$;
create function public._tanqueo(p_id uuid, p_mas jsonb default '{}') returns uuid language sql as $$
  select public.crear_tanqueo_admin(jsonb_build_object('client_id', p_id, 'equipo_id', public._eq('VOL-95'),
    'despachado_por', '00000000-0000-0000-0000-0000000000f6', 'obra_id', '00000000-0000-0000-0000-0000000b0095',
    'fecha', public.fecha_local(now()) - 3, 'combustible', 'ACPM', 'galones', 10.5, 'precio_galon', 10000,
    'ciudad', 'Mahates', 'lectura', 5000, 'entregado_a_nombre', 'Conductor 95') || p_mas)
$$;
create function public._falla(p_sql text, p_texto text, p_msg text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'FALLÓ: %', p_msg;
exception when raise_exception then
  if sqlerrm not like p_texto then raise exception 'FALLÓ: % (%)', p_msg, sqlerrm; end if;
  raise notice 'ok  %', p_msg;
end $$;
grant execute on function public._viaje(uuid, jsonb), public._tanqueo(uuid, jsonb), public._falla(text, text, text) to authenticated;

-- El conductor pide combustible hace 3 días y manda un viaje diciendo que lo hizo la oficina.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f5', true);
set local role authenticated;
insert into public.solicitudes_combustible (client_id, solicitante_id, equipo_id, capturado_en)
values ('00000000-0000-0000-0000-0000000095c1', auth.uid(), public._eq('VOL-95'), (public.fecha_local(now()) - 3 + time '15:00') at time zone 'America/Bogota');
insert into public.viajes_material (client_id, conductor_id, equipo_id, fecha, material_otro, m3, capturado_en, hecho_por)
values ('00000000-0000-0000-0000-0000000095a0', auth.uid(), public._eq('VOL-95'), current_date, 'Arena', 7, now() - interval '5 days', auth.uid());
select public._afirmar((select hecho_por is null and obra_id = '00000000-0000-0000-0000-0000000b0095' from public.viajes_material
                         where client_id = '00000000-0000-0000-0000-0000000095a0'),
  'el celular no puede decir que un viaje lo hizo la administradora');
do $$ begin
  perform public._viaje(gen_random_uuid());
  raise exception 'FALLÓ: un conductor creó un viaje por el panel';
exception when insufficient_privilege then raise notice 'ok  solo la administradora crea viajes desde el panel';
end $$;
do $$ begin
  perform public._tanqueo(gen_random_uuid());
  raise exception 'FALLÓ: un conductor creó un tanqueo por el panel';
exception when insufficient_privilege then raise notice 'ok  solo la administradora crea tanqueos desde el panel';
end $$;
reset role;
select public._como('admin');
set local role authenticated;
select public._afirmar((select c ->> 'conductor_id' = '00000000-0000-0000-0000-0000000000f5' and c ->> 'recibe' = 'Conductor 95'
                           and c ->> 'despachador_id' = '00000000-0000-0000-0000-0000000000f6'
                           and c ->> 'obra_id' = '00000000-0000-0000-0000-0000000b0095' and (c ->> 'viajes_dia')::int = 0
                          from public.contexto_oficina(public._eq('VOL-95'), public.fecha_local(now()) - 3) c),
  'propone el conductor, la obra, quién despacha y quién recibe de ese día');
select public._viaje('00000000-0000-0000-0000-0000000095a1', '{"hora_cargue": "08:00", "hora_descargue": "09:30"}');
select public._viaje('00000000-0000-0000-0000-0000000095a1');
select public._viaje('00000000-0000-0000-0000-0000000095a2');
select public._afirmar((select count(*) = 2 and bool_and(estado = 'enviado' and hecho_por = auth.uid() and numero is not null
                               and conductor_id = '00000000-0000-0000-0000-0000000000f5' and fecha = public.fecha_local(now()) - 3)
                          from public.viajes_material where client_id::text like '%95a1' or client_id::text like '%95a2'),
  'viajes de la administradora: varios al día, a nombre del conductor, con quién los hizo y sin repetirse');
select public._afirmar((select to_char(hora_descargue at time zone 'America/Bogota', 'HH24:MI') = '09:30' and capturado_en = hora_descargue
                          from public.viajes_material where client_id = '00000000-0000-0000-0000-0000000095a1'),
  'las horas del viaje son las de Colombia');
select public._falla('select public._viaje(gen_random_uuid(), ''{"hora_cargue": "10:00", "hora_descargue": "09:00"}'')', '%antes del cargue%', 'viaje: no se descarga antes de cargar');
select public._falla('select public._viaje(gen_random_uuid(), ''{"material_otro": " "}'')', '%material%', 'viaje: pide el material');
select public._falla('select public._viaje(gen_random_uuid(), ''{"m3": 0}'')', '%m³%', 'viaje: pide los m³');
select public._falla('select public._viaje(gen_random_uuid(), ''{"conductor_id": "00000000-0000-0000-0000-0000000000f6"}'')', '%conductor de volqueta%', 'viaje: solo de un conductor de volqueta');
select public._falla('select public._viaje(gen_random_uuid(), jsonb_build_object(''fecha'', public.fecha_local(now()) + 1))', '%no ha llegado%', 'viaje: ni de un día que no ha llegado');

select public._tanqueo('00000000-0000-0000-0000-0000000095b1', '{"recibo": "R-95", "pagado_hyn": false}');
select public._tanqueo('00000000-0000-0000-0000-0000000095b1');
select public._afirmar((select estado = 'enviado' and hecho_por = auth.uid() and valor_cop = 105000 and pagado_hyn = false and numero is not null
                               and despachado_por = '00000000-0000-0000-0000-0000000000f6' and to_char(capturado_en at time zone 'America/Bogota', 'HH24:MI') = '00:00'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000095b1'),
  'tanqueo de la administradora: con quién lo hizo, su valor calculado y sin inventar la hora');
select public._afirmar((select estado = 'atendida' and atendida_en >= capturado_en from public.solicitudes_combustible where client_id = '00000000-0000-0000-0000-0000000095c1'),
  'y atiende el pedido de combustible de ese día');
select public._falla('select public._tanqueo(gen_random_uuid(), jsonb_build_object(''fecha'', public.fecha_local(now()) - 2, ''lectura'', 4000))', '%menor que la del tanqueo anterior (5000)%', 'tanqueo: la lectura no baja');
select public._falla('select public._tanqueo(gen_random_uuid(), jsonb_build_object(''fecha'', public.fecha_local(now()) - 4, ''lectura'', 6000))', '%mayor que la del tanqueo siguiente (5000)%', 'ni pasa la del siguiente');
select public._falla('select public._tanqueo(gen_random_uuid(), ''{"ciudad": ""}'')', '%ciudad%', 'tanqueo: pide la ciudad');
select public._falla('select public._tanqueo(gen_random_uuid(), ''{"precio_galon": null}'')', '%precio%', 'y el precio del galón');
select public._tanqueo('00000000-0000-0000-0000-0000000095b2', '{"equipo_id": null, "recibo": "r-95"}');
select public._afirmar((select equipo_id is null and lectura is null and obra_id = '00000000-0000-0000-0000-0000000b0095'
                               and estado = 'a_revisar' and motivo_revision like 'recibo repetido%'
                          from public.tanqueos where client_id = '00000000-0000-0000-0000-0000000095b2'),
  'tanqueo a Bodega: con obra, sin lectura, y un recibo repetido queda a revisar');
reset role;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f5', true);
set local role authenticated;
select public._afirmar((select count(*) filter (where x ->> 'hecho_en_oficina' = 'true') = 2 and count(*) filter (where x ->> 'hecho_en_oficina' = 'false') = 1
                          from jsonb_array_elements(public.mis_reportes()) x where x ->> 'tipo' = 'viaje'),
  'Mis reportes dice cuáles viajes se hicieron en la oficina');
reset role;
select public._como('admin');
update public.parametros set valor = 'false' where clave = 'controles_admin';
set local role authenticated;
select public._falla('select public._viaje(gen_random_uuid())', '%apagada%', 'apagada la opción, no se crean más viajes');
select public._falla('select public._tanqueo(gen_random_uuid())', '%apagada%', 'ni tanqueos');
reset role;
update public.parametros set valor = 'true' where clave = 'controles_admin';

-- Días con la máquina parada: EXC-94 tuvo una falla crítica de hace 6 a hace 3 días y EXC-93 estuvo varada.
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000f7', 'op94@hyn.local'), ('00000000-0000-0000-0000-0000000000f8', 'op93@hyn.local');
insert into public.perfiles (id, usuario, nombre, rol) values
  ('00000000-0000-0000-0000-0000000000f7', 'op94', 'Operador 94', 'operador'), ('00000000-0000-0000-0000-0000000000f8', 'op93', 'Operador 93', 'operador');
insert into public.equipos (codigo, tipo, unidad) values ('EXC-94', 'EXCAVADORA', 'h'), ('EXC-93', 'EXCAVADORA', 'h');
insert into public.asignaciones (perfil_id, equipo_id, desde) values
  ('00000000-0000-0000-0000-0000000000f7', public._eq('EXC-94'), now() - interval '20 days'),
  ('00000000-0000-0000-0000-0000000000f8', public._eq('EXC-93'), now() - interval '20 days');
create function public._dia(p_dias int) returns tstzrange language sql as $$
  select tstzrange((public.fecha_local(now()) - p_dias)::timestamp at time zone 'America/Bogota',
                   (public.fecha_local(now()) - p_dias + 1)::timestamp at time zone 'America/Bogota', '[)')
$$;
insert into public.novedades (origen, client_id, tipo, reportada_por, equipo_id, critico, descripcion, abierta_en, estado, cierre, orden_trabajo, mecanico_nombre, corregida_en, cerrada_en)
values ('campo', gen_random_uuid(), 'dano', '00000000-0000-0000-0000-0000000000f7', public._eq('EXC-94'), true, 'Sin frenos', lower(public._dia(6)) + interval '9 hours', 'cerrada', 'corregida', 'OT-94', 'Mecánico', now(), lower(public._dia(3)) + interval '15 hours');
select public._afirmar(not public.equipo_parado(public._eq('EXC-94'), public._dia(6)) and public.equipo_parado(public._eq('EXC-94'), public._dia(5))
                   and public.equipo_parado(public._eq('EXC-94'), public._dia(4)) and not public.equipo_parado(public._eq('EXC-94'), public._dia(3)),
  'parada: solo los días enteros; el que se dañó y el que volvió a operar se piden');
insert into public.auditoria (tabla, registro_id, operacion, antes, despues, hecho_en) values
  ('equipos', public._eq('EXC-93'), 'UPDATE', '{"estado_manual": "operativo"}', '{"estado_manual": "varado"}', lower(public._dia(6)) + interval '9 hours'),
  ('equipos', public._eq('EXC-93'), 'UPDATE', '{"notas": null}', '{"notas": "x"}', lower(public._dia(5)) + interval '9 hours'),
  ('equipos', public._eq('EXC-93'), 'UPDATE', '{"estado_manual": "varado"}', '{"estado_manual": "mantenimiento"}', lower(public._dia(4)) + interval '9 hours'),
  ('equipos', public._eq('EXC-93'), 'UPDATE', '{"estado_manual": "mantenimiento"}', '{"estado_manual": "operativo"}', lower(public._dia(3)) + interval '9 hours');
select public._afirmar((select array_agg(d order by d) filter (where public.equipo_parado(public._eq('EXC-93'), public._dia(d))) = array[4, 5] from generate_series(1, 7) d),
  'parada: varada y después en mantenimiento cuenta seguido, con el estado que tenía cada día');
select public._como('admin');
select public._afirmar((select count(*) from jsonb_array_elements(public.controles_faltantes(public.fecha_local(now()) - 7, public.fecha_local(now()) - 1)) x where x ->> 'equipo' in ('EXC-93', 'EXC-94'))
                     = 2 * (select count(*) from generate_series(1, 7) d where d not in (4, 5) and extract(isodow from public.fecha_local(now()) - d) < 7),
  'los días parada no salen como controles que faltan');
select public._afirmar(public.dias_parados(array['EXC-93'], public.fecha_local(now()) - 7, public.fecha_local(now()) + 7)
                     = (select coalesce(jsonb_agg(jsonb_build_object('equipo', 'EXC-93', 'fecha', f) order by f), '[]')
                          from (select public.fecha_local(now()) - d as f from unnest(array[4, 5]) d) x where extract(isodow from f) < 7),
  'dias_parados: solo los de las máquinas pedidas, de lunes a sábado');
select public._como('op1');
do $$ begin perform public.dias_parados(array['EXC-93'], current_date - 7, current_date); raise exception 'FALLÓ: un operador vio los días parada';
exception when insufficient_privilege then raise notice 'ok  los días parada solo los ve la administradora'; end $$;
select public._como('admin');
select public._afirmar(public.tablero_hoy() -> 'sin_control_diario' @> '[{"equipo": "EXC-93"}]', 'Hoy pide el control de una máquina que opera');
insert into public.novedades (origen, client_id, tipo, reportada_por, equipo_id, critico, descripcion, abierta_en)
values ('campo', gen_random_uuid(), 'dano', '00000000-0000-0000-0000-0000000000f8', public._eq('EXC-93'), true, 'Sin frenos', now() - interval '2 days');
select public._afirmar(not public.tablero_hoy() -> 'sin_control_diario' @> '[{"equipo": "EXC-93"}]', 'y no el de una que lleva parada todo el día');

-- Permisos: sin sesión no se llama ninguna función, tampoco las que se creen después.
create function public._nueva() returns int language sql as 'select 1';
select public._afirmar((select coalesce(string_agg(p.proname, ', '), '') = '' from pg_proc p
                         where p.pronamespace = 'public'::regnamespace and (p.proname not like '\_%' or p.proname = '_nueva')
                           and has_function_privilege('anon', p.oid, 'execute')
                           and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')),
  'sin iniciar sesión no se puede llamar ninguna función');
select public._afirmar(not has_function_privilege('authenticated', 'public.marcar_preop_liberados(uuid)', 'execute')
                   and has_function_privilege('authenticated', 'public.enviar_preoperacional(jsonb)', 'execute'),
  'las internas tampoco las llama quien inició sesión; las de la app sí');

\echo 'TODAS LAS PRUEBAS PASARON'
rollback;
