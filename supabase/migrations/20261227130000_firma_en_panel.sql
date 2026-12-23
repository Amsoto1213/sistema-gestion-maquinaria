-- =============================================================================
-- S8 (decisión de Amilcar, 23-dic-2026): el operario o el encargado de la obra
-- puede firmar el control diario él mismo en la pantalla del panel. La
-- administradora abre el reporte y le pasa el equipo; ella no firma por nadie.
--
-- Queda dicho que se firmó en el panel, con qué usuario abierto y a qué hora. La
-- imagen es el mismo adjunto que manda el celular (orden 1 operario, 2 la obra).
-- =============================================================================

alter table public.reportes_diarios
  add column operario_firmado_en      timestamptz,
  add column firma_operario_panel_por uuid references public.perfiles (id),
  add column firma_obra_panel_por     uuid references public.perfiles (id),
  add constraint rd_firma_operario_panel_ck check ((operario_firmado_en is null) = (firma_operario_panel_por is null)),
  add constraint rd_firma_obra_panel_ck check (firma_obra_panel_por is null or representante_firmado_en is not null);

comment on column public.reportes_diarios.operario_firmado_en is 'Cuándo firmó el operario en la pantalla del panel. Null = firmó en el celular o no ha firmado.';
comment on column public.reportes_diarios.firma_operario_panel_por is 'Usuario que tenía abierto el panel cuando firmó el operario. No es quien firmó.';
comment on column public.reportes_diarios.firma_obra_panel_por is 'Usuario que tenía abierto el panel cuando firmó la obra. No es quien firmó.';

-- Lo que manda un celular nunca dice que se hizo o se firmó en el panel.
create or replace function public.limpiar_hecho_por()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not es_admin() then
    new.hecho_por := null;
    new.operario_firmado_en := null;
    new.firma_operario_panel_por := null;
    new.firma_obra_panel_por := null;
  end if;
  return new;
end $$;

-- La imagen se sube antes con subir-adjunto: sin imagen no hay firma. Nunca
-- reemplaza una firma que ya estaba.
create function public.firmar_en_panel(p_reporte uuid, p_papel text, p_nombre text default null, p_cedula text default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  v reportes_diarios;
  v_nombre text := nullif(trim(p_nombre), '');
  v_cedula text := nullif(trim(p_cedula), '');
begin
  if not es_admin() then raise exception 'Solo se firma desde el panel de la administradora' using errcode = '42501'; end if;
  if p_papel is null or p_papel not in ('operario', 'obra') then raise exception 'No se conoce esa firma' using errcode = 'P0001'; end if;
  select * into v from reportes_diarios where id = p_reporte for update;
  if not found then raise exception 'No se encontró el reporte' using errcode = 'P0001'; end if;
  if v.estado = 'anulado' then raise exception 'Ese reporte está anulado' using errcode = 'P0001'; end if;
  if (p_papel = 'operario' and v.operario_firmado_en is not null) or (p_papel = 'obra' and v.representante_firmado_en is not null) then
    raise exception 'Ese reporte ya tiene esa firma' using errcode = 'P0001';
  end if;
  if p_papel = 'obra' and (v_nombre is null or v_cedula is null) then
    raise exception 'Escriba el nombre y la cédula de quien firma' using errcode = 'P0001';
  end if;
  if length(v_nombre) > 120 or length(v_cedula) > 30 then
    raise exception 'El nombre o la cédula es muy largo' using errcode = 'P0001';
  end if;
  if not exists (select 1 from adjuntos
                  where entidad = 'reporte_diario' and entidad_client_id = v.client_id and categoria = 'firma'
                    and orden = case p_papel when 'operario' then 1 else 2 end and subido_por = auth.uid()) then
    raise exception 'La firma no se guardó. Firme de nuevo.' using errcode = 'P0001';
  end if;

  perform set_config('app.motivo', 'Firma en la pantalla del panel', true);
  if p_papel = 'operario' then
    update reportes_diarios set operario_firmado_en = now(), firma_operario_panel_por = auth.uid() where id = v.id;
  else
    update reportes_diarios
       set representante_nombre = v_nombre, representante_cedula = v_cedula, representante_firmado_en = now(), firma_obra_panel_por = auth.uid()
     where id = v.id;
  end if;
  perform set_config('app.motivo', '', true);
end $$;
grant execute on function public.firmar_en_panel(uuid, text, text, text) to authenticated;
