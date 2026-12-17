-- =============================================================================
-- HU-12 (S6): el operador ve su control diario de hoy y pide una corrección
--
-- pedir_correccion(client_id, nota): solo el operador dueño del reporte y solo
-- el de hoy. No cambia lo reportado: lo marca "a revisar" con la nota en
-- motivo_revision, y la administradora lo corrige en el panel (HU-23). Queda en
-- la auditoría con el motivo "Pedido del operador".
-- =============================================================================

create function public.pedir_correccion(p_client_id uuid, p_nota text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_r    reportes_diarios;
  v_nota text := nullif(trim(p_nota), '');
begin
  select * into v_r from reportes_diarios where client_id = p_client_id;
  if not found or v_r.operador_id is distinct from auth.uid() then
    raise exception 'No se encontró su reporte' using errcode = '42501';
  end if;
  if v_r.estado = 'anulado' then
    raise exception 'Ese reporte está anulado' using errcode = 'P0001';
  end if;
  if v_r.fecha <> fecha_local(now()) then
    raise exception 'Solo puede pedir corrección del reporte de hoy' using errcode = 'P0001';
  end if;
  if v_nota is null or length(v_nota) < 5 then
    raise exception 'Escriba qué hay que corregir' using errcode = 'P0001';
  end if;
  if length(v_nota) > 300 then
    raise exception 'La nota es muy larga (máximo 300 letras)' using errcode = 'P0001';
  end if;
  perform set_config('app.motivo', 'Pedido del operador', true);
  update reportes_diarios
     set estado = 'a_revisar',
         motivo_revision = 'El operador pide corrección: ' || v_nota
   where id = v_r.id;
  perform set_config('app.motivo', '', true);
end $$;

grant execute on function public.pedir_correccion(uuid, text) to authenticated;
