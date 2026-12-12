-- =============================================================================
-- S3 · HU-08: el control diario exige el preoperacional del día.
-- Con el parámetro en true:
--   - el servidor manda a revisar un control diario sin preoperacional del día
--     ("sin preoperacional del día"; nunca lo rechaza, regla 3);
--   - la app (lee `parametros` en datos_campo) solo habilita el control diario
--     con el preoperacional del día guardado, y con NO APTO solo admite varado
--     o mantenimiento.
-- Volver atrás: update public.parametros set valor = 'false'::jsonb
--               where clave = 'exigir_preoperacional';
-- =============================================================================

update public.parametros
   set valor = 'true'::jsonb,
       descripcion = 'El control diario exige el preoperacional del día (activo desde S3)'
 where clave = 'exigir_preoperacional';
