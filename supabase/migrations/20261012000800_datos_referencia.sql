-- =============================================================================
-- 0800 · Datos de referencia (generado por supabase/scripts/generar_datos_referencia.py)
-- FT-SST-001 v2 (oct-2026): 234 ítems, 92 críticos. No editar a mano.
-- =============================================================================

insert into public.parametros (clave, valor, descripcion) values
  ('zona_horaria', '"America/Bogota"'::jsonb, 'Zona horaria para la fecha de cada reporte'),
  ('plazo_restr_horas', '72'::jsonb, 'Plazo de corrección de una novedad no crítica (RESTR.)'),
  ('max_horas_dia', '24'::jsonb, 'Máximo de horas de horómetro entre dos controles diarios'),
  ('exigir_preoperacional', 'false'::jsonb, 'El control diario exige el preoperacional del día (activar en S3)'),
  ('dominio_usuarios', '"hyn.local"'::jsonb, 'Dominio del correo sintético de Auth (usuario@dominio)'),
  ('foto_max_kb', '500'::jsonb, 'Tamaño máximo de una foto comprimida en el celular');

insert into public.tipos_equipo (codigo, nombre, clase, familia, unidad, prefijo_codigo) values
  ('VOLQUETA', 'Volqueta', 'mayor', 'VC', 'km', 'VOL'),
  ('CAMION', 'Camión', 'mayor', 'VC', 'km', 'VH'),
  ('CAMIONETA', 'Camioneta', 'mayor', 'VL', 'km', 'VH'),
  ('MOTOCARRO', 'Motocarro', 'mayor', 'VL', 'km', 'VH'),
  ('EXCAVADORA', 'Excavadora', 'mayor', 'EX', 'h', 'EXC'),
  ('MINIEXCAVADORA', 'Miniexcavadora', 'mayor', 'EX', 'h', 'MEX'),
  ('MINICARGADOR', 'Minicargador', 'mayor', 'ML', 'h', 'MN'),
  ('RETROEXCAVADORA', 'Retroexcavadora', 'mayor', 'ML', 'h', 'RC'),
  ('MOTONIVELADORA', 'Motoniveladora', 'mayor', 'ML', 'h', 'MT'),
  ('RODILLO_TANDEM', 'Rodillo tándem (benitín)', 'mayor', 'CP', 'h', 'CP'),
  ('VIBROCOMPACTADOR', 'Vibrocompactador', 'mayor', 'CP', 'h', 'CP'),
  ('RANA', 'Rana (vibrocompactadora)', 'menor', null, 'ninguna', 'RAN'),
  ('CANGURO', 'Canguro (apisonador)', 'menor', null, 'ninguna', 'CAN'),
  ('TROMPO', 'Trompo (mezcladora)', 'menor', null, 'ninguna', 'TRO');

insert into public.materiales (nombre) values
  ('Arena lavada'),
  ('Arena de Colombia'),
  ('Arena de Rotinet'),
  ('Arena de cantera'),
  ('Zahorra'),
  ('Piedra'),
  ('Triturado'),
  ('Relleno arenoso'),
  ('China'),
  ('Piedra de enchape'),
  ('Relleno Bayunca'),
  ('Tierra negra'),
  ('Polvillo'),
  ('Retiro de escombros');

insert into public.resumenes (clave, nombre, descripcion, funcion, orden) values
  ('r1_flota_por_obra', 'Flota por obra', 'Equipos APTO / RESTR. / NO APTO en cada obra activa', 'resumen_r1_flota_por_obra', 1),
  ('r2_novedades_abiertas', 'Novedades abiertas', 'Antigüedad y tipo; resalta las que vencen en menos de 24 h', 'resumen_r2_novedades_abiertas', 2),
  ('r3_cumplimiento_operador', 'Cumplimiento por operador', '% de días con preoperacional y control diario', 'resumen_r3_cumplimiento_operador', 3),
  ('r4_consumo_equipo', 'Consumo por equipo', 'Galones, horas o km, gal/h o km/gal contra el periodo anterior', 'resumen_r4_consumo_equipo', 4),
  ('r5_semana_obra', 'Semana por obra', 'Horas, galones, viajes, m3, novedades cerradas vs. abiertas', 'resumen_r5_semana_obra', 5),
  ('r6_disciplina_vobo', 'Disciplina de Vo.Bo.', 'Reportes sin firma y firmados fuera de plazo', 'resumen_r6_disciplina_vobo', 6),
  ('r7_utilizacion', 'Utilización de flota', 'Horas trabajadas / horas disponibles por equipo', 'resumen_r7_utilizacion', 7),
  ('r8_combustible_despachado', 'Combustible despachado', 'Galones por obra y equipo contra el periodo anterior', 'resumen_r8_combustible_despachado', 8);
-- activo = false hasta que exista su función (HU-29 / HU-30).

-- VC: VOLQUETAS Y CAMIONES (60 ítems, 22 críticos)
with p as (
  insert into public.plantillas_inspeccion (familia, codigo_formato, version, titulo, vigente_desde)
  values ('VC', 'FT-SST-001-VC', 2, 'VOLQUETAS Y CAMIONES', '2026-10-01') returning id
)
insert into public.plantilla_items (plantilla_id, numero, seccion, seccion_orden, texto, critico, aplica_a)
select p.id, v.* from p, (values
  (1, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Licencia de conducción vigente y de la categoría que exige el vehículo', true, null::text[]),
  (2, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'SOAT vigente', true, null::text[]),
  (3, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Revisión técnico-mecánica y de emisiones vigente', true, null::text[]),
  (4, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Licencia de tránsito (tarjeta de propiedad) en el vehículo', false, null::text[]),
  (5, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Pólizas de responsabilidad civil vigentes', false, null::text[]),
  (6, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Conductor apto: descansado, sin alcohol, sin sustancias psicoactivas ni medicamentos que afecten la conducción', true, null::text[]),
  (7, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'EPP completo (casco, botas, chaleco reflectivo, gafas, guantes, protector auditivo)', false, null::text[]),
  (8, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Nivel de aceite del motor', false, null::text[]),
  (9, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Nivel de refrigerante (con motor frío)', false, null::text[]),
  (10, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Nivel de líquido de dirección hidráulica', false, null::text[]),
  (11, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Nivel de aceite hidráulico del volco', false, null::text[]),
  (12, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Correas (tensión y estado) y mangueras sin grietas', false, null::text[]),
  (13, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Sin fugas de aceite, combustible, refrigerante, hidráulico o aire', true, null::text[]),
  (14, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Indicador de restricción del filtro de aire', false, null::text[]),
  (15, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Batería: bornes ajustados, sin sulfato y bien sujeta', false, null::text[]),
  (16, 'MOTOR Y FLUIDOS (motor apagado, vehículo nivelado)', 2, 'Drenaje del separador de agua del combustible (trampa)', false, null::text[]),
  (17, 'SISTEMA DE FRENOS DE AIRE', 3, 'Presión de aire llega al rango de operación; alarma de baja presión se apaga', true, null::text[]),
  (18, 'SISTEMA DE FRENOS DE AIRE', 3, 'Purga diaria de tanques de aire (sin agua ni aceite)', false, null::text[]),
  (19, 'SISTEMA DE FRENOS DE AIRE', 3, 'Sin fugas de aire audibles (mangueras, válvulas, cámaras de freno)', true, null::text[]),
  (20, 'SISTEMA DE FRENOS DE AIRE', 3, 'Freno de servicio eficaz (prueba a baja velocidad)', true, null::text[]),
  (21, 'SISTEMA DE FRENOS DE AIRE', 3, 'Freno de parqueo sostiene el vehículo cargado', true, null::text[]),
  (22, 'SISTEMA DE FRENOS DE AIRE', 3, 'Freno de motor / ahogador (si aplica)', false, null::text[]),
  (23, 'DIRECCIÓN, SUSPENSIÓN Y CHASIS', 4, 'Dirección sin juego excesivo, vibraciones ni ruidos', true, null::text[]),
  (24, 'DIRECCIÓN, SUSPENSIÓN Y CHASIS', 4, 'Ballestas completas, sin hojas rotas; grapas (abrazaderas) ajustadas', true, null::text[]),
  (25, 'DIRECCIÓN, SUSPENSIÓN Y CHASIS', 4, 'Amortiguadores, barras y bujes de suspensión', false, null::text[]),
  (26, 'DIRECCIÓN, SUSPENSIÓN Y CHASIS', 4, 'Cardán, crucetas y soportes', false, null::text[]),
  (27, 'DIRECCIÓN, SUSPENSIÓN Y CHASIS', 4, 'Chasis sin fisuras ni soldaduras improvisadas', false, null::text[]),
  (28, 'LLANTAS Y RINES', 5, 'Presión de inflado correcta (calibrador o inspección visual)', false, null::text[]),
  (29, 'LLANTAS Y RINES', 5, 'Labrado dentro del mínimo permitido; sin cortes, abultamientos ni desgaste irregular', true, null::text[]),
  (30, 'LLANTAS Y RINES', 5, 'Tuercas completas y ajustadas; rines sin fisuras', true, null::text[]),
  (31, 'LLANTAS Y RINES', 5, 'Llantas gemelas sin contacto entre sí y sin piedras incrustadas', false, null::text[]),
  (32, 'LLANTAS Y RINES', 5, 'Llanta de repuesto en buen estado', false, null::text[]),
  (33, 'VOLCO / TOLVA', 6, 'Cilindro de levante sin fugas, golpes ni rayas en el vástago', true, null::text[]),
  (34, 'VOLCO / TOLVA', 6, 'Toma de fuerza (PTO) engrana y desengrana correctamente', false, null::text[]),
  (35, 'VOLCO / TOLVA', 6, 'Mando de levante y testigo de volco arriba funcionan', false, null::text[]),
  (36, 'VOLCO / TOLVA', 6, 'Seguro mecánico (traba) del volco para trabajos debajo de él', true, null::text[]),
  (37, 'VOLCO / TOLVA', 6, 'Compuerta trasera: bisagras, pasadores y cierre seguros', true, null::text[]),
  (38, 'VOLCO / TOLVA', 6, 'Pasadores de pivote del volco engrasados y asegurados', false, null::text[]),
  (39, 'VOLCO / TOLVA', 6, 'Carpa / lona en buen estado para cubrir el material', false, null::text[]),
  (40, 'VOLCO / TOLVA', 6, 'Platón sin perforaciones que generen derrame de material', false, null::text[]),
  (41, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Luces altas y bajas', false, null::text[]),
  (42, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Direccionales delanteras, traseras y luces de parqueo', false, null::text[]),
  (43, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Luces de freno (stop)', true, null::text[]),
  (44, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Luces de reversa y alarma de retroceso', true, null::text[]),
  (45, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Luces demarcadoras (gálibo) y cintas reflectivas', false, null::text[]),
  (46, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Tablero: testigos, manómetros, velocímetro e indicador de combustible', false, null::text[]),
  (47, 'LUCES Y SISTEMA ELÉCTRICO', 7, 'Pito / bocina', true, null::text[]),
  (48, 'CABINA Y SEGURIDAD', 8, 'Cinturón de seguridad (anclaje y retracción)', true, null::text[]),
  (49, 'CABINA Y SEGURIDAD', 8, 'Espejos retrovisores laterales y convexos completos, ajustados y limpios', true, null::text[]),
  (50, 'CABINA Y SEGURIDAD', 8, 'Parabrisas sin fisuras que limiten la visibilidad; limpiabrisas y lavador', false, null::text[]),
  (51, 'CABINA Y SEGURIDAD', 8, 'Puertas, chapas, escalones y agarraderas', false, null::text[]),
  (52, 'CABINA Y SEGURIDAD', 8, 'Silla del conductor (ajuste y anclaje)', false, null::text[]),
  (53, 'CABINA Y SEGURIDAD', 8, 'Cabina en orden, sin objetos sueltos cerca de los pedales', false, null::text[]),
  (54, 'CABINA Y SEGURIDAD', 8, 'GPS / rastreador satelital operativo', false, null::text[]),
  (55, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 9, 'Extintor con carga vigente, manómetro en verde y soporte firme', true, null::text[]),
  (56, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 9, 'Botiquín de primeros auxilios completo', false, null::text[]),
  (57, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 9, 'Gato con capacidad para el vehículo y cruceta', false, null::text[]),
  (58, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 9, 'Dos señales de carretera (triángulos reflectivos) y linterna', false, null::text[]),
  (59, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 9, 'Dos tacos para bloquear el vehículo', false, null::text[]),
  (60, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 9, 'Caja de herramientas básica y kit antiderrames', false, null::text[])
) v(numero, seccion, seccion_orden, texto, critico, aplica_a);

-- VL: VEHÍCULOS LIVIANOS (CAMIONETAS Y MOTOCARROS) (39 ítems, 16 críticos)
with p as (
  insert into public.plantillas_inspeccion (familia, codigo_formato, version, titulo, vigente_desde)
  values ('VL', 'FT-SST-001-VL', 2, 'VEHÍCULOS LIVIANOS (CAMIONETAS Y MOTOCARROS)', '2026-10-01') returning id
)
insert into public.plantilla_items (plantilla_id, numero, seccion, seccion_orden, texto, critico, aplica_a)
select p.id, v.* from p, (values
  (1, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Licencia de conducción vigente y de la categoría que exige el vehículo', true, null::text[]),
  (2, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'SOAT vigente', true, null::text[]),
  (3, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Revisión técnico-mecánica y de emisiones vigente', true, null::text[]),
  (4, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Licencia de tránsito (tarjeta de propiedad) en el vehículo', false, null::text[]),
  (5, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Pólizas de responsabilidad civil vigentes', false, null::text[]),
  (6, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'Conductor apto: descansado, sin alcohol, sin sustancias psicoactivas ni medicamentos que afecten la conducción', true, null::text[]),
  (7, 'DOCUMENTOS Y CONDICIÓN DEL CONDUCTOR', 1, 'EPP completo (casco, botas, chaleco reflectivo, gafas, guantes, protector auditivo)', false, null::text[]),
  (8, 'MOTOR Y FLUIDOS', 2, 'Nivel de aceite del motor', false, null::text[]),
  (9, 'MOTOR Y FLUIDOS', 2, 'Nivel de refrigerante (con motor frío)', false, null::text[]),
  (10, 'MOTOR Y FLUIDOS', 2, 'Nivel de líquido de frenos', false, null::text[]),
  (11, 'MOTOR Y FLUIDOS', 2, 'Nivel de líquido de dirección hidráulica (si aplica)', false, null::text[]),
  (12, 'MOTOR Y FLUIDOS', 2, 'Correas y mangueras sin grietas', false, null::text[]),
  (13, 'MOTOR Y FLUIDOS', 2, 'Sin fugas de aceite, combustible o refrigerante', true, null::text[]),
  (14, 'MOTOR Y FLUIDOS', 2, 'Batería: bornes ajustados y bien sujeta', false, null::text[]),
  (15, 'FRENOS, DIRECCIÓN Y SUSPENSIÓN', 3, 'Freno de servicio eficaz (prueba a baja velocidad)', true, null::text[]),
  (16, 'FRENOS, DIRECCIÓN Y SUSPENSIÓN', 3, 'Freno de parqueo sostiene el vehículo', true, null::text[]),
  (17, 'FRENOS, DIRECCIÓN Y SUSPENSIÓN', 3, 'Dirección sin juego excesivo ni ruidos', true, null::text[]),
  (18, 'FRENOS, DIRECCIÓN Y SUSPENSIÓN', 3, 'Suspensión y amortiguadores', false, null::text[]),
  (19, 'FRENOS, DIRECCIÓN Y SUSPENSIÓN', 3, 'Motocarro: cadena de transmisión tensionada y lubricada; guayas de acelerador y embrague', false, array['MOTOCARRO']),
  (20, 'LLANTAS', 4, 'Presión de inflado correcta', false, null::text[]),
  (21, 'LLANTAS', 4, 'Labrado dentro del mínimo permitido; sin cortes ni abultamientos', true, null::text[]),
  (22, 'LLANTAS', 4, 'Tuercas / pernos completos y ajustados', true, null::text[]),
  (23, 'LLANTAS', 4, 'Llanta de repuesto en buen estado', false, null::text[]),
  (24, 'LUCES Y SISTEMA ELÉCTRICO', 5, 'Luces altas y bajas', false, null::text[]),
  (25, 'LUCES Y SISTEMA ELÉCTRICO', 5, 'Direccionales y luces de parqueo', false, null::text[]),
  (26, 'LUCES Y SISTEMA ELÉCTRICO', 5, 'Luces de freno (stop)', true, null::text[]),
  (27, 'LUCES Y SISTEMA ELÉCTRICO', 5, 'Luces de reversa y alarma de retroceso (si aplica)', false, null::text[]),
  (28, 'LUCES Y SISTEMA ELÉCTRICO', 5, 'Tablero: testigos e indicadores', false, null::text[]),
  (29, 'LUCES Y SISTEMA ELÉCTRICO', 5, 'Pito / bocina', true, null::text[]),
  (30, 'CABINA, CARGA Y SEGURIDAD', 6, 'Cinturones de seguridad (camioneta) / casco certificado (motocarro)', true, null::text[]),
  (31, 'CABINA, CARGA Y SEGURIDAD', 6, 'Espejos retrovisores completos y ajustados', true, null::text[]),
  (32, 'CABINA, CARGA Y SEGURIDAD', 6, 'Parabrisas, limpiabrisas y lavador', false, null::text[]),
  (33, 'CABINA, CARGA Y SEGURIDAD', 6, 'Puertas, chapas y asientos', false, null::text[]),
  (34, 'CABINA, CARGA Y SEGURIDAD', 6, 'Carga asegurada con amarres, sin exceder capacidad ni llevar personas en el platón', true, null::text[]),
  (35, 'CABINA, CARGA Y SEGURIDAD', 6, 'GPS / rastreador satelital operativo', false, null::text[]),
  (36, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 7, 'Extintor con carga vigente, manómetro en verde y soporte firme', true, null::text[]),
  (37, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 7, 'Botiquín de primeros auxilios completo', false, null::text[]),
  (38, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 7, 'Gato, cruceta, dos tacos y caja de herramientas', false, null::text[]),
  (39, 'EQUIPO DE CARRETERA Y EMERGENCIAS (Ley 769 de 2002, art. 30)', 7, 'Dos señales de carretera (triángulos reflectivos) y linterna', false, null::text[])
) v(numero, seccion, seccion_orden, texto, critico, aplica_a);

-- EX: EXCAVADORAS Y MINIEXCAVADORAS (SOBRE ORUGAS) (47 ítems, 18 críticos)
with p as (
  insert into public.plantillas_inspeccion (familia, codigo_formato, version, titulo, vigente_desde)
  values ('EX', 'FT-SST-001-EX', 2, 'EXCAVADORAS Y MINIEXCAVADORAS (SOBRE ORUGAS)', '2026-10-01') returning id
)
insert into public.plantilla_items (plantilla_id, numero, seccion, seccion_orden, texto, critico, aplica_a)
select p.id, v.* from p, (values
  (1, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Operador autorizado, con certificado de competencia / curso de operación vigente', true, null::text[]),
  (2, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Documentos de la máquina en cabina (registro RUNT de maquinaria, póliza, manual del operador)', false, null::text[]),
  (3, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Operador apto: descansado, sin alcohol, sin sustancias psicoactivas ni medicamentos que afecten la operación', true, null::text[]),
  (4, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'EPP completo (casco, botas, chaleco reflectivo, gafas, guantes, protector auditivo)', false, null::text[]),
  (5, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Área revisada: redes eléctricas aéreas y subterráneas, tuberías, taludes y terreno estable', true, null::text[]),
  (6, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Radio de acción / giro delimitado con conos y cinta; sin personal dentro', true, null::text[]),
  (7, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Comunicación acordada con el auxiliar o señalero (señales manuales o radio)', false, null::text[]),
  (8, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de aceite del motor', false, null::text[]),
  (9, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de refrigerante (con motor frío)', false, null::text[]),
  (10, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de aceite hidráulico (visor)', false, null::text[]),
  (11, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Combustible suficiente para la jornada; tapa en buen estado', false, null::text[]),
  (12, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Drenaje del separador de agua del combustible', false, null::text[]),
  (13, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Indicador de restricción del filtro de aire', false, null::text[]),
  (14, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Radiador y enfriador de aceite limpios (sin barro ni hojas)', false, null::text[]),
  (15, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Correas y mangueras del motor', false, null::text[]),
  (16, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Batería e interruptor de corte maestro', false, null::text[]),
  (17, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Sin fugas de aceite, combustible, refrigerante o hidráulico', true, null::text[]),
  (18, 'SISTEMA HIDRÁULICO', 4, 'Cilindros de pluma, brazo y balde sin fugas ni rayas en vástagos', true, null::text[]),
  (19, 'SISTEMA HIDRÁULICO', 4, 'Mangueras y tubos sin roces, fisuras ni abombamientos', true, null::text[]),
  (20, 'SISTEMA HIDRÁULICO', 4, 'Palanca de bloqueo de mandos (seguridad del pilotaje) funciona', true, null::text[]),
  (21, 'TREN DE RODAJE', 5, 'Tensión de cadenas correcta (comba según manual)', false, null::text[]),
  (22, 'TREN DE RODAJE', 5, 'Zapatas completas y pernos ajustados', false, null::text[]),
  (23, 'TREN DE RODAJE', 5, 'Rodillos superiores e inferiores sin fugas ni desgaste anormal', false, null::text[]),
  (24, 'TREN DE RODAJE', 5, 'Rueda guía, resorte tensor y protectores', false, null::text[]),
  (25, 'TREN DE RODAJE', 5, 'Rueda motriz (sprocket) y mando final sin fugas', false, null::text[]),
  (26, 'ESTRUCTURA E IMPLEMENTOS', 6, 'Pluma y brazo sin fisuras ni soldaduras improvisadas', true, null::text[]),
  (27, 'ESTRUCTURA E IMPLEMENTOS', 6, 'Balde, dientes, adaptadores y cuchillas laterales completos', false, null::text[]),
  (28, 'ESTRUCTURA E IMPLEMENTOS', 6, 'Pasadores y bujes engrasados (engrase diario) y con seguros', false, null::text[]),
  (29, 'ESTRUCTURA E IMPLEMENTOS', 6, 'Acople rápido con seguro mecánico activado (si aplica)', true, null::text[]),
  (30, 'ESTRUCTURA E IMPLEMENTOS', 6, 'Tornamesa (rodamiento de giro) y freno de giro', false, null::text[]),
  (31, 'ESTRUCTURA E IMPLEMENTOS', 6, 'Hoja topadora (miniexcavadora, si aplica)', false, array['MINIEXCAVADORA']),
  (32, 'CABINA Y SEGURIDAD', 7, 'Estructura de cabina / ROPS-FOPS sin daños', true, null::text[]),
  (33, 'CABINA Y SEGURIDAD', 7, 'Cinturón de seguridad (anclaje y retracción)', true, null::text[]),
  (34, 'CABINA Y SEGURIDAD', 7, 'Joysticks y pedales de traslación responden correctamente', true, null::text[]),
  (35, 'CABINA Y SEGURIDAD', 7, 'Freno de traslación / parqueo sostiene la máquina', true, null::text[]),
  (36, 'CABINA Y SEGURIDAD', 7, 'Alarma de traslación y de giro', true, null::text[]),
  (37, 'CABINA Y SEGURIDAD', 7, 'Pito / bocina', true, null::text[]),
  (38, 'CABINA Y SEGURIDAD', 7, 'Espejos y cámara (si aplica) completos y limpios', true, null::text[]),
  (39, 'CABINA Y SEGURIDAD', 7, 'Vidrios sin fisuras; limpiabrisas', false, null::text[]),
  (40, 'CABINA Y SEGURIDAD', 7, 'Pasamanos y escalones en buen estado (tres puntos de apoyo)', false, null::text[]),
  (41, 'CABINA Y SEGURIDAD', 7, 'Silla del operador (ajuste y anclaje)', false, null::text[]),
  (42, 'CABINA Y SEGURIDAD', 7, 'Luces de trabajo y baliza giratoria', false, null::text[]),
  (43, 'CABINA Y SEGURIDAD', 7, 'Tablero: testigos, alarmas y horómetro', false, null::text[]),
  (44, 'CABINA Y SEGURIDAD', 7, 'GPS / rastreador satelital operativo', false, null::text[]),
  (45, 'EMERGENCIAS Y AMBIENTE', 8, 'Extintor con carga vigente, manómetro en verde y soporte firme', true, null::text[]),
  (46, 'EMERGENCIAS Y AMBIENTE', 8, 'Botiquín de primeros auxilios completo', false, null::text[]),
  (47, 'EMERGENCIAS Y AMBIENTE', 8, 'Kit antiderrames disponible', false, null::text[])
) v(numero, seccion, seccion_orden, texto, critico, aplica_a);

-- ML: MAQUINARIA SOBRE LLANTAS (MINICARGADOR, RETROEXCAVADORA, MOTONIVELADORA) (49 ítems, 21 críticos)
with p as (
  insert into public.plantillas_inspeccion (familia, codigo_formato, version, titulo, vigente_desde)
  values ('ML', 'FT-SST-001-ML', 2, 'MAQUINARIA SOBRE LLANTAS (MINICARGADOR, RETROEXCAVADORA, MOTONIVELADORA)', '2026-10-01') returning id
)
insert into public.plantilla_items (plantilla_id, numero, seccion, seccion_orden, texto, critico, aplica_a)
select p.id, v.* from p, (values
  (1, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Operador autorizado, con certificado de competencia / curso de operación vigente', true, null::text[]),
  (2, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Documentos de la máquina en cabina (registro RUNT de maquinaria, póliza, manual del operador)', false, null::text[]),
  (3, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Operador apto: descansado, sin alcohol, sin sustancias psicoactivas ni medicamentos que afecten la operación', true, null::text[]),
  (4, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'EPP completo (casco, botas, chaleco reflectivo, gafas, guantes, protector auditivo)', false, null::text[]),
  (5, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Área revisada: redes eléctricas aéreas y subterráneas, tuberías, taludes y terreno estable', true, null::text[]),
  (6, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Radio de acción / giro delimitado con conos y cinta; sin personal dentro', true, null::text[]),
  (7, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Comunicación acordada con el auxiliar o señalero (señales manuales o radio)', false, null::text[]),
  (8, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de aceite del motor', false, null::text[]),
  (9, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de refrigerante (con motor frío)', false, null::text[]),
  (10, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de aceite hidráulico', false, null::text[]),
  (11, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Nivel de aceite de transmisión', false, null::text[]),
  (12, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Combustible suficiente; drenaje del separador de agua', false, null::text[]),
  (13, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Indicador de restricción del filtro de aire', false, null::text[]),
  (14, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Radiador y enfriador de aceite limpios', false, null::text[]),
  (15, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Correas, mangueras y batería', false, null::text[]),
  (16, 'MOTOR Y FLUIDOS (máquina en terreno plano, implemento apoyado en el piso)', 3, 'Sin fugas de aceite, combustible, refrigerante o hidráulico (incluye ejes y diferenciales)', true, null::text[]),
  (17, 'SISTEMA HIDRÁULICO', 4, 'Cilindros sin fugas ni rayas en vástagos', true, null::text[]),
  (18, 'SISTEMA HIDRÁULICO', 4, 'Mangueras y tubos sin roces, fisuras ni abombamientos', true, null::text[]),
  (19, 'FRENOS, DIRECCIÓN Y LLANTAS', 5, 'Freno de servicio eficaz', true, null::text[]),
  (20, 'FRENOS, DIRECCIÓN Y LLANTAS', 5, 'Freno de parqueo sostiene la máquina', true, null::text[]),
  (21, 'FRENOS, DIRECCIÓN Y LLANTAS', 5, 'Dirección / articulación responde sin juego excesivo', true, null::text[]),
  (22, 'FRENOS, DIRECCIÓN Y LLANTAS', 5, 'Llantas: presión, sin cortes ni abultamientos', false, null::text[]),
  (23, 'FRENOS, DIRECCIÓN Y LLANTAS', 5, 'Tuercas de rines completas y ajustadas', true, null::text[]),
  (24, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Cucharón / balde, cuchillas y dientes completos', false, null::text[]),
  (25, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Pasadores y bujes engrasados y con seguros', false, null::text[]),
  (26, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Acople rápido con seguro activado', true, null::text[]),
  (27, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Minicargador: barra de seguridad bloquea mandos al levantarla', true, array['MINICARGADOR']),
  (28, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Minicargador: soporte (puntal) de brazos disponible para mantenimiento', false, array['MINICARGADOR']),
  (29, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Retroexcavadora: estabilizadores suben, bajan y sostienen sin descender', true, array['RETROEXCAVADORA']),
  (30, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Retroexcavadora: brazo, balde y seguro de giro para transporte', false, array['RETROEXCAVADORA']),
  (31, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Motoniveladora: hoja, cuchillas y esquineros', false, array['MOTONIVELADORA']),
  (32, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Motoniveladora: círculo, cilindros de levante y desplazamiento de hoja', false, array['MOTONIVELADORA']),
  (33, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Motoniveladora: tándem sin fugas; escarificador / ripper (si aplica)', false, array['MOTONIVELADORA']),
  (34, 'IMPLEMENTOS (marque N/A lo que no aplique al equipo)', 6, 'Bloqueo de articulación para mantenimiento y transporte', false, null::text[]),
  (35, 'CABINA Y SEGURIDAD', 7, 'Estructura de cabina / ROPS-FOPS sin daños', true, null::text[]),
  (36, 'CABINA Y SEGURIDAD', 7, 'Cinturón de seguridad (anclaje y retracción)', true, null::text[]),
  (37, 'CABINA Y SEGURIDAD', 7, 'Palancas, joysticks y pedales responden correctamente', true, null::text[]),
  (38, 'CABINA Y SEGURIDAD', 7, 'Alarma de retroceso', true, null::text[]),
  (39, 'CABINA Y SEGURIDAD', 7, 'Pito / bocina', true, null::text[]),
  (40, 'CABINA Y SEGURIDAD', 7, 'Espejos completos y limpios', true, null::text[]),
  (41, 'CABINA Y SEGURIDAD', 7, 'Vidrios sin fisuras; limpiabrisas', false, null::text[]),
  (42, 'CABINA Y SEGURIDAD', 7, 'Pasamanos y escalones (tres puntos de apoyo)', false, null::text[]),
  (43, 'CABINA Y SEGURIDAD', 7, 'Silla del operador (ajuste y anclaje)', false, null::text[]),
  (44, 'CABINA Y SEGURIDAD', 7, 'Luces de trabajo, direccionales y baliza giratoria', false, null::text[]),
  (45, 'CABINA Y SEGURIDAD', 7, 'Tablero: testigos, alarmas y horómetro', false, null::text[]),
  (46, 'CABINA Y SEGURIDAD', 7, 'GPS / rastreador satelital operativo', false, null::text[]),
  (47, 'EMERGENCIAS Y AMBIENTE', 8, 'Extintor con carga vigente, manómetro en verde y soporte firme', true, null::text[]),
  (48, 'EMERGENCIAS Y AMBIENTE', 8, 'Botiquín de primeros auxilios completo', false, null::text[]),
  (49, 'EMERGENCIAS Y AMBIENTE', 8, 'Kit antiderrames disponible', false, null::text[])
) v(numero, seccion, seccion_orden, texto, critico, aplica_a);

-- CP: COMPACTADORES Y RODILLOS VIBRATORIOS (39 ítems, 15 críticos)
with p as (
  insert into public.plantillas_inspeccion (familia, codigo_formato, version, titulo, vigente_desde)
  values ('CP', 'FT-SST-001-CP', 2, 'COMPACTADORES Y RODILLOS VIBRATORIOS', '2026-10-01') returning id
)
insert into public.plantilla_items (plantilla_id, numero, seccion, seccion_orden, texto, critico, aplica_a)
select p.id, v.* from p, (values
  (1, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Operador autorizado, con certificado de competencia / curso de operación vigente', true, null::text[]),
  (2, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Documentos de la máquina en cabina (registro RUNT de maquinaria, póliza, manual del operador)', false, null::text[]),
  (3, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'Operador apto: descansado, sin alcohol, sin sustancias psicoactivas ni medicamentos que afecten la operación', true, null::text[]),
  (4, 'DOCUMENTOS Y CONDICIÓN DEL OPERADOR', 1, 'EPP completo (casco, botas, chaleco reflectivo, gafas, guantes, protector auditivo)', false, null::text[]),
  (5, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Área revisada: redes eléctricas aéreas y subterráneas, tuberías, taludes y terreno estable', true, null::text[]),
  (6, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Radio de acción / giro delimitado con conos y cinta; sin personal dentro', true, null::text[]),
  (7, 'ÁREA DE TRABAJO (antes de iniciar)', 2, 'Comunicación acordada con el auxiliar o señalero (señales manuales o radio)', false, null::text[]),
  (8, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Nivel de aceite del motor', false, null::text[]),
  (9, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Nivel de refrigerante (con motor frío)', false, null::text[]),
  (10, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Nivel de aceite hidráulico', false, null::text[]),
  (11, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Nivel de aceite del excitador de vibración (según manual)', false, null::text[]),
  (12, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Combustible suficiente; drenaje del separador de agua', false, null::text[]),
  (13, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Indicador de restricción del filtro de aire', false, null::text[]),
  (14, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Radiador y enfriador limpios; correas, mangueras y batería', false, null::text[]),
  (15, 'MOTOR Y FLUIDOS (máquina en terreno plano)', 3, 'Sin fugas de aceite, combustible, refrigerante o hidráulico', true, null::text[]),
  (16, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Superficie del tambor sin abolladuras ni material adherido', false, null::text[]),
  (17, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Raspadores (rascadores) ajustados y en buen estado', false, null::text[]),
  (18, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Soportes elásticos (amortiguadores de caucho) del tambor sin fisuras', false, null::text[]),
  (19, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Vibración activa y desactiva (alta / baja amplitud)', false, null::text[]),
  (20, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Sistema de riego: tanque con agua, bomba y boquillas (rodillo tándem)', false, array['RODILLO_TANDEM']),
  (21, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Llantas traseras: presión y tuercas (vibrocompactador)', false, array['VIBROCOMPACTADOR']),
  (22, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Articulación central sin juego; bloqueo de articulación disponible', true, null::text[]),
  (23, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Palanca de avance regresa a neutro y la máquina se detiene', true, null::text[]),
  (24, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Freno de servicio / parqueo sostiene la máquina en pendiente', true, null::text[]),
  (25, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Parada de emergencia funciona', true, null::text[]),
  (26, 'TAMBOR, VIBRACIÓN Y TRASLACIÓN', 4, 'Dirección responde correctamente', true, null::text[]),
  (27, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Estructura ROPS sin daños', true, null::text[]),
  (28, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Cinturón de seguridad (anclaje y retracción)', true, null::text[]),
  (29, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Alarma de retroceso', true, null::text[]),
  (30, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Pito / bocina', true, null::text[]),
  (31, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Espejos completos y limpios', false, null::text[]),
  (32, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Pasamanos, escalones y plataforma antideslizante', false, null::text[]),
  (33, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Silla del operador (ajuste y anclaje)', false, null::text[]),
  (34, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Luces de trabajo y baliza giratoria', false, null::text[]),
  (35, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'Tablero: testigos, alarmas y horómetro', false, null::text[]),
  (36, 'PUESTO DE OPERACIÓN Y SEGURIDAD', 5, 'GPS / rastreador satelital operativo', false, null::text[]),
  (37, 'EMERGENCIAS Y AMBIENTE', 6, 'Extintor con carga vigente, manómetro en verde y soporte firme', true, null::text[]),
  (38, 'EMERGENCIAS Y AMBIENTE', 6, 'Botiquín de primeros auxilios completo', false, null::text[]),
  (39, 'EMERGENCIAS Y AMBIENTE', 6, 'Kit antiderrames disponible', false, null::text[])
) v(numero, seccion, seccion_orden, texto, critico, aplica_a);
