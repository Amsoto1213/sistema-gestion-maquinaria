-- =============================================================================
-- Ninguna función de la base se puede llamar sin iniciar sesión
--
-- 20261012000700 quiso que las funciones nuevas nacieran sin permiso, pero lo
-- quitó solo para el esquema public. El permiso que Postgres da a todos (PUBLIC)
-- es global y ese comando no lo toca: 33 funciones quedaron abiertas. Casi todas
-- revisan al usuario por dentro; marcar_preop_liberados no, y podía marcar como
-- liberado un NO APTO sin fallas críticas abiertas.
--
-- Los permisos que cada migración dio a authenticated se conservan.
-- =============================================================================

revoke execute on all functions in schema public from public, anon;

-- Las usan triggers que corren con el permiso de quien reporta; no leen datos.
grant execute on function public.lugar_normal(text), public.recibo_normal(text) to authenticated;

-- Sin "in schema": así sí se quita el permiso por defecto de las que vengan.
alter default privileges revoke execute on functions from public;
