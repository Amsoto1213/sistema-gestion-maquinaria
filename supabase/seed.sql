-- Datos de desarrollo (solo `supabase db reset` local; nunca en prod).
-- Equipos: hoja EQUIPOS del FT-SST-001 v2. En prod se cargan con el importador de HU-07,
-- que además reporta las inconsistencias (ver notas).

insert into public.obras (nombre, direccion) values ('Obra piloto (por definir, Q4)', 'Cartagena');

insert into public.equipos (codigo, tipo, marca, linea, placa, modelo_anio, motor, serie, notas) values
  ('VOL-01', 'VOLQUETA',        'CHEVROLET',    'CYZ',        'WGV076', 2013, '6WF1-451175',      'JALCYZ51LD7000052', null),
  ('VOL-02', 'VOLQUETA',        'FREIGHTLINER', '114SD',      null,     2024, '471952S1084337',   '1FVG3DV7RHD7646',   'Placa pendiente'),
  ('VOL-03', 'VOLQUETA',        'FREIGHTLINER', '114SD',      null,     2024, '471952S1089938',   '1FVHG3DV2RHVD7649', 'Placa pendiente'),
  ('VH-01',  'CAMION',          'CHEVROLET',    null,         'WGU838', 2015, '1009369',          'YQ09U4958',         'En hoja GPS figura como CM-01'),
  ('VH-02',  'CAMIONETA',       'NISSAN',       'NAVARA',     'BPR848', 2012, 'KHX54530',         'CAT0140KVSZL02249', 'En hoja GPS figura como CMT-02; verificar serie'),
  ('VH-03',  'MOTOCARRO',       'VAISAND',      null,         '304AFV', 2025, '173MC8R101223',    'L6XHDR1A3S0000161', null),
  ('EXC-1',  'EXCAVADORA',      'HITACHI',      'ZX210LC-5B', null,     2026, '892002',           'HCMDCK90C00308932', null),
  ('EXC-2',  'EXCAVADORA',      'CATERPILLAR',  '320GX',      null,     2025, 'TZ401995',         'CAT00320PWGE10104', null),
  ('EXC-3',  'EXCAVADORA',      'CATERPILLAR',  '320GX',      null,     2026, 'TZ403079',         'CAT00320AWGE10224', null),
  ('MEX-01', 'MINIEXCAVADORA',  'YANMAR',       'VIO35-6B',   null,     2024, '216501',           'BK213',             null),
  ('MEX-02', 'MINIEXCAVADORA',  'YANMAR',       'VIO35-6B',   null,     2024, '216430',           'BK226',             null),
  ('MN-01',  'MINICARGADOR',    'BOBCAT',       'S185',       null,     2005, null,               '519028928',         'Falta No. de motor'),
  ('MN-02',  'MINICARGADOR',    'BOBCAT',       'S570',       null,     2015, 'BFJ2441',          'A7U714909',         'En hoja GPS MN-02 es un HYUNDAI HSL850'),
  ('MN-03',  'MINICARGADOR',    'CASE',         'SR210B',     null,     2026, '001115057',        'NSM473713',         'Motor: verificar (origen OO1115057)'),
  ('MN-04',  'MINICARGADOR',    'CATERPILLAR',  '236D3',      null,     2025, 'J3414917',         'CAT0236DHR4D01598', null),
  ('RC-01',  'RETROEXCAVADORA', 'HYUNDAI',      'H940C',      null,     2015, 'R009376X',         'HHKU601CE0000498',  null),
  ('RC-02',  'RETROEXCAVADORA', 'BOBCAT',       '8760',       null,     2022, 'NL85090*S051931H', 'DBIB5JFEVN001105',  'Verificar línea'),
  ('RC-03',  'RETROEXCAVADORA', 'CATERPILLAR',  '416',        null,     2026, 'HC712628',         null,                'Serie igual a MN-04 (CAT0236DHR4D01598): verificar en placa'),
  ('MT-01',  'MOTONIVELADORA',  'SEM',          'SEM915',     null,     2023, 'H9237017687',      'SEM00915HS9600262', null),
  ('CP-01',  'RODILLO_TANDEM',  'AMMANN',       'ARX26-2',    null,     2024, '7PC6115',          '3063322',           null),
  ('CP-02',  'VIBROCOMPACTADOR','BOMAG',        'BW219',      null,     2006, '10127163',         '101582771011',      null);
