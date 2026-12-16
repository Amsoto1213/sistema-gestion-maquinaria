-- Datos de desarrollo (solo `supabase db reset` local; nunca en prod).
-- Equipos: codificación MTO-CODIFICACION de H&N (25 equipos, dic-2026), con motor y serie
-- corregidos según la tarjeta de propiedad o la póliza cuando no cuadraban. En la columna placa de
-- la maquinaria va el No. de registro (MC…), que es lo que H&N anota como placa. En prod se cargan con el importador de HU-07,
-- que además reporta las inconsistencias (ver notas).

insert into public.obras (nombre, direccion) values ('Obra piloto (por definir, Q4)', 'Cartagena');

insert into public.equipos (codigo, tipo, marca, linea, placa, modelo_anio, motor, serie, notas) values
  ('VOL-01', 'VOLQUETA',        'CHEVROLET',    'CYZ',        'WGV076',   2013, '6WF1-451175',      'JALCYZ51LD7000052', null),
  ('VOL-02', 'VOLQUETA',        'FREIGHTLINER', '114SD',      'QJZ862',   2024, '471952S1089938',   '1FVHG3DV2RHVD7649', 'Motor y chasis según la póliza; la codificación los trae cruzados con VOL-03'),
  ('VOL-03', 'VOLQUETA',        'FREIGHTLINER', '114SD',      'QJZ870',   2024, '471952S1084337',   '1FVHG3DV7RHVD7646', 'Motor y chasis según la póliza; la codificación los trae cruzados con VOL-02'),
  ('VH-01',  'CAMION',          'CHEVROLET',    'NHR',        'WGU838',   2015, '1P7694',           '9GDNLR55XFB037573', 'Motor y serie según la licencia de tránsito'),
  ('VH-02',  'CAMIONETA',       'NISSAN',       'NAVARA',     'BPR848',   2012, 'YD25335930T',      'MNTVCUD40Z0037803', 'Motor y serie según la licencia de tránsito'),
  ('VH-03',  'MOTOCARRO',       'VAISAND',      'DB300ZH',    '304AFV',   2025, '173MC8R101223',    'L6XHDR1A3S0000161', null),
  ('VH-04',  'CAMION',          'CHEVROLET',    'FRR',        'LZR655',   2023, '4HK1-0NP686',      '9GDFRR900PB504308', null),
  ('EXC-01', 'EXCAVADORA',      'HITACHI',      'ZX210LC-5B', 'MC757741', 2026, '892002',           'HCMDCK90C00308932', null),
  ('EXC-02', 'EXCAVADORA',      'CATERPILLAR',  '320GX',      'MC763040', 2025, 'TZ401995',         'CAT00320PWGE10104', null),
  ('EXC-03', 'EXCAVADORA',      'CATERPILLAR',  '320GX',      'MC768626', 2026, 'TZ403079',         'CAT00320AWGE10224', null),
  ('EXC-04', 'EXCAVADORA',      'CATERPILLAR',  '320GX',      'MC773864', 2026, null,               'CAT00320VWGE10352', 'Falta No. de motor'),
  ('MEX-01', 'MINIEXCAVADORA',  'YANMAR',       'VIO35-6B',   'MC692803', 2024, '216501',           'BK213',             null),
  ('MEX-02', 'MINIEXCAVADORA',  'YANMAR',       'VIO35-6B',   'MC692804', 2024, '216430',           'BK226',             null),
  ('MN-01',  'MINICARGADOR',    'BOBCAT',       'S185',       'MC702614', 2005, '02E0101',          '519028928',         'Motor según la tarjeta de registro'),
  ('MN-02',  'MINICARGADOR',    'BOBCAT',       'S570',       'MI025827', 2015, '8FJ2441',          'A7U714909',         'Motor según la tarjeta de registro'),
  ('MN-03',  'MINICARGADOR',    'CASE',         'SR210B',     'MC763547', 2026, '001115057',        'NSM473713',         'Motor: verificar (origen OO1115057)'),
  ('MN-04',  'MINICARGADOR',    'CATERPILLAR',  '236D3',      'MC762214', 2025, 'J3414917',         'CAT0236DHR4D01598', null),
  ('MN-05',  'MINICARGADOR',    'CASE',         'SR175B',     'MC774274', 2027, 'IR85246U114486M',  'NTM479453',         null),
  ('MN-06',  'MINICARGADOR',    'CATERPILLAR',  '236D3',      'MC770572', 2025, 'J3412760',         'CAT0236DHR4D01214', null),
  ('RC-01',  'RETROEXCAVADORA', 'HYUNDAI',      'H940C',      'MC017994', 2015, 'R009376X',         'HHKU601CE0000498',  'Serie: verificar (el maestro dice HHKHU601CE0000498)'),
  ('RC-02',  'RETROEXCAVADORA', 'BOBCAT',       'B760',       'MC569736', 2022, 'NL85090*S051931H', 'DBIB5JFEVN001105',  'Serie: verificar (el maestro dice DBIB5JFEVN0011105)'),
  ('RC-03',  'RETROEXCAVADORA', 'CATERPILLAR',  '416',        'MC764767', 2026, 'HC712628',         'CAT00416CH9P01280', 'Serie según la tarjeta de registro'),
  ('MT-01',  'MOTONIVELADORA',  'SEM',          'SEM915',     'MC892605', 2023, 'H9237017687',      'SEM00915HS9600262', null),
  ('CP-01',  'RODILLO_TANDEM',  'AMMANN',       'ARX26-2',    'MC664192', 2024, '7PC6115',          '3063322',           null),
  ('CP-02',  'VIBROCOMPACTADOR','BOMAG',        'BW219',      'MC766996', 2006, '10127163',         '101582771011',      null);

-- Valor hora máquina (lista de maquinaria de H&N); la migración control_diario_prc003 hace lo mismo en dev y prod.
insert into public.tarifas_equipo (equipo_id, tarifa_hora)
select e.id, t.valor
  from public.equipos e
  join (values ('MINICARGADOR', 90000), ('MINIEXCAVADORA', 125000), ('RETROEXCAVADORA', 140000),
               ('RODILLO_TANDEM', 100000)) t (tipo, valor) on t.tipo = e.tipo
on conflict (equipo_id) do nothing;
