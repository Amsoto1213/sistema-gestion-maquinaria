-- =============================================================================
-- Flota y materiales según los archivos de H&N (16-dic-2026)
--
-- 1. Códigos de excavadora con dos dígitos, como los escribe H&N (EXC-01…EXC-04).
-- 2. Motor y serie que no cuadraban con la tarjeta de propiedad o la póliza, y el
--    No. de registro (MC…) de la maquinaria como placa.
--    Cada corrección solo toca la fila si todavía tiene el dato viejo: en una base
--    sin esos equipos, o ya corregida a mano, no cambia nada.
-- 3. Materiales del control de viajes propio de H&N (MTO-FTO-009). Los de la lista
--    impresa del proveedor que H&N no usa quedan inactivos (los viajes viejos los
--    conservan).
-- Los equipos nuevos (VH-04, EXC-04, MN-05, MN-06) entran con el importador desde
-- la codificación, no por migración.
-- =============================================================================

-- 1. EXC-1 → EXC-01 (si no existe ya el código nuevo)
update public.equipos e
   set codigo = 'EXC-0' || split_part(e.codigo, '-', 2)
 where e.codigo ~ '^EXC-[1-9]$'
   and not exists (select 1 from public.equipos x where x.codigo = 'EXC-0' || split_part(e.codigo, '-', 2));

-- 2. Correcciones de motor y serie.
-- Las volquetas Freightliner tenían motor y chasis cruzados: se liberan primero
-- para no chocar con el índice único de serie.
update public.equipos
   set serie = null, motor = null
 where (codigo = 'VOL-02' and serie = '1FVG3DV7RHD7646')
    or (codigo = 'VOL-03' and serie = '1FVHG3DV2RHVD7649');
update public.equipos
   set serie = '1FVHG3DV2RHVD7649', motor = '471952S1089938', placa = coalesce(placa, 'QJZ862')
 where codigo = 'VOL-02' and serie is null and motor is null;
update public.equipos
   set serie = '1FVHG3DV7RHVD7646', motor = '471952S1084337', placa = coalesce(placa, 'QJZ870')
 where codigo = 'VOL-03' and serie is null and motor is null;

update public.equipos set linea = 'NHR', motor = '1P7694', serie = '9GDNLR55XFB037573'
 where codigo = 'VH-01' and serie = 'YQ09U4958';
update public.equipos set motor = 'YD25335930T', serie = 'MNTVCUD40Z0037803'
 where codigo = 'VH-02' and serie = 'CAT0140KVSZL02249';
update public.equipos set serie = 'CAT00416CH9P01280'
 where codigo = 'RC-03' and serie is null;
update public.equipos set motor = '02E0101'
 where codigo = 'MN-01' and motor is null;
update public.equipos set motor = '8FJ2441'
 where codigo = 'MN-02' and motor = 'BFJ2441';
update public.equipos set linea = 'B760'
 where codigo = 'RC-02' and linea = '8760';

-- No. de registro de la maquinaria (tarjeta de registro): H&N lo anota como placa y
-- sirve para buscar la máquina al tanquear. Solo donde la placa está vacía.
update public.equipos e set placa = v.registro
  from (values ('EXC-01', 'MC757741'), ('EXC-02', 'MC763040'), ('EXC-03', 'MC768626'),
               ('MEX-01', 'MC692803'), ('MEX-02', 'MC692804'), ('MN-01', 'MC702614'),
               ('MN-02', 'MI025827'), ('MN-03', 'MC763547'), ('MN-04', 'MC762214'),
               ('RC-01', 'MC017994'), ('RC-02', 'MC569736'), ('RC-03', 'MC764767'),
               ('MT-01', 'MC892605'), ('CP-01', 'MC664192'), ('CP-02', 'MC766996')) v (codigo, registro)
 where e.codigo = v.codigo and e.placa is null
   and not exists (select 1 from public.equipos x where upper(x.placa) = v.registro);

-- 3. Materiales de H&N
insert into public.materiales (nombre) values
  ('Residuo de excavación'),
  ('Crudo'),
  ('Sub base'),
  ('Base'),
  ('Afirmado'),
  ('Arena'),
  ('Triturado de 1"'),
  ('Triturado de 1/2"'),
  ('Cemento'),
  ('China fracturada')
on conflict (nombre) do update set activo = true;

update public.materiales set activo = false
 where nombre in ('Arena lavada', 'Arena de Colombia', 'Arena de Rotinet', 'Arena de cantera',
                  'Piedra', 'Triturado', 'Relleno arenoso', 'China', 'Piedra de enchape',
                  'Relleno Bayunca', 'Tierra negra', 'Retiro de escombros');
