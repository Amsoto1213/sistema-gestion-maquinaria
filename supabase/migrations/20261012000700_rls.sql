-- =============================================================================
-- 0700 · Seguridad por filas (RLS)
-- Regla general: la administradora ve y corrige todo; cada persona de campo ve
-- solo lo suyo. Los reportes los inserta el propio celular (o la RPC); obra,
-- equipo y persona los fija el servidor. Adjuntos los escribe solo la Edge Function.
-- =============================================================================

do $$
declare t text;
begin
  foreach t in array array[
    'parametros', 'perfiles', 'obras', 'tipos_equipo', 'equipos', 'asignaciones', 'materiales', 'firmas',
    'plantillas_inspeccion', 'plantilla_items', 'preoperacionales', 'preoperacional_items',
    'reportes_diarios', 'solicitudes_combustible', 'tanqueos', 'viajes_material', 'adjuntos',
    'novedades', 'alertas', 'resumenes', 'preferencias_tablero', 'auditoria']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- Catálogos de lectura para cualquier usuario activo; escritura solo admin ----------------
do $$
declare t text;
begin
  foreach t in array array['parametros', 'obras', 'tipos_equipo', 'equipos', 'materiales',
                           'plantillas_inspeccion', 'plantilla_items', 'resumenes']
  loop
    execute format('create policy leer_activos on public.%I for select to authenticated
                    using (public.mi_rol() is not null)', t);
    execute format('create policy admin_escribe on public.%I for all to authenticated
                    using (public.es_admin()) with check (public.es_admin())', t);
  end loop;
end $$;

-- Perfiles ------------------------------------------------------------------------------
-- Alta de usuarios: Edge Function con service role (crea auth.users + perfil).
create policy ver_propio_o_admin on public.perfiles for select to authenticated
  using (id = auth.uid() or public.es_admin());
create policy admin_actualiza on public.perfiles for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Asignaciones ------------------------------------------------------------------------
create policy ver_propia_o_admin on public.asignaciones for select to authenticated
  using (perfil_id = auth.uid() or public.es_admin());
create policy admin_escribe on public.asignaciones for all to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Firmas guardadas: solo su dueña ---------------------------------------------------------
create policy ver_propia on public.firmas for select to authenticated
  using (perfil_id = auth.uid() or public.es_admin());
create policy crear_propia on public.firmas for insert to authenticated
  with check (perfil_id = auth.uid());

-- Reportes de campo -----------------------------------------------------------------------
-- Preoperacional: se inserta solo con la RPC enviar_preoperacional (security definer).
create policy ver_propio_o_admin on public.preoperacionales for select to authenticated
  using (operador_id = auth.uid() or public.es_admin());
create policy admin_actualiza on public.preoperacionales for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

create policy ver_por_cabecera on public.preoperacional_items for select to authenticated
  using (exists (select 1 from public.preoperacionales p
                  where p.id = preoperacional_id and (p.operador_id = auth.uid() or public.es_admin())));
create policy admin_actualiza on public.preoperacional_items for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

create policy ver_propio_o_admin on public.reportes_diarios for select to authenticated
  using (operador_id = auth.uid() or public.es_admin());
create policy operador_inserta on public.reportes_diarios for insert to authenticated
  with check (public.mi_rol() = 'operador' and operador_id = auth.uid());
create policy admin_actualiza on public.reportes_diarios for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

create policy ver_propio_o_admin on public.tanqueos for select to authenticated
  using (despachado_por = auth.uid() or public.es_admin());
create policy encargado_inserta on public.tanqueos for insert to authenticated
  with check (public.mi_rol() = 'combustible' and despachado_por = auth.uid());
create policy admin_actualiza on public.tanqueos for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

create policy ver_propio_o_admin on public.viajes_material for select to authenticated
  using (conductor_id = auth.uid() or public.es_admin());
create policy conductor_inserta on public.viajes_material for insert to authenticated
  with check (public.mi_rol() = 'volquetero' and conductor_id = auth.uid());
create policy admin_actualiza on public.viajes_material for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Solicitudes: las ve quien la pidió, la administradora y el encargado de esa obra.
create policy ver_solicitud on public.solicitudes_combustible for select to authenticated
  using (solicitante_id = auth.uid() or public.es_admin()
         or (public.mi_rol() = 'combustible' and obra_id = (
               select a.obra_id from public.asignaciones a
                where a.perfil_id = auth.uid() and a.vigencia @> now())));
create policy campo_solicita on public.solicitudes_combustible for insert to authenticated
  with check (public.mi_rol() in ('operador', 'volquetero') and solicitante_id = auth.uid());
create policy admin_actualiza on public.solicitudes_combustible for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Adjuntos: lectura; la escritura es de la Edge Function (service role, sin RLS).
create policy ver_adjunto on public.adjuntos for select to authenticated
  using (subido_por = auth.uid() or public.es_admin());

-- Novedades, alertas y auditoría: solo la administradora ------------------------------------
create policy admin_todo on public.novedades for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
create policy admin_lee on public.alertas for select to authenticated using (public.es_admin());
create policy admin_marca_vista on public.alertas for update to authenticated
  using (public.es_admin()) with check (public.es_admin());
create policy admin_lee on public.auditoria for select to authenticated using (public.es_admin());

-- Preferencias del tablero: cada quien las suyas ---------------------------------------------
create policy propias on public.preferencias_tablero for all to authenticated
  using (perfil_id = auth.uid()) with check (perfil_id = auth.uid());

-- Funciones -------------------------------------------------------------------------------
-- Ninguna RPC para anónimos; las internas (triggers, ayudas) tampoco para authenticated.
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.mi_rol(), public.es_admin(), public.param(text), public.fecha_local(timestamptz),
  public.inicio_semana(date, int), public.siguiente_codigo(text), public.items_aplicables(uuid, uuid),
  public.lectura_anterior(uuid, date), public.estado_calculado(uuid, public.estado_equipo),
  public.prioridad_estado(public.estado_equipo), public.sumar_motivo(text, text),
  public.datos_campo(), public.enviar_preoperacional(jsonb), public.asignar(uuid, uuid, uuid, timestamptz),
  public.dar_vobo_preoperacionales(uuid[], timestamptz), public.firmar_reportes_diarios(uuid[]),
  public.cerrar_novedad(uuid, text, text, timestamptz, uuid), public.firma_vigente(),
  public.corregir_reporte(text, uuid, jsonb, text)
to authenticated;
-- Funciones nuevas: sin execute por defecto; cada migración otorga lo que expone.
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
