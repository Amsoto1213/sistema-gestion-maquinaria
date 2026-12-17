-- =============================================================================
-- HU-23 (S6): detalle, corrección y anulación de reportes por la administradora
--
-- La corrección ya existe: corregir_reporte(tabla, id, cambios, motivo) escribe
-- con el motivo y el trigger auditar() guarda antes y después. Aquí, la lectura
-- de esa auditoría para el panel: cada cambio de un reporte con quién, cuándo,
-- el motivo y, por campo, el valor anterior y el nuevo.
-- =============================================================================

create function public.cambios_reporte(p_tabla text, p_id uuid)
returns table (hecho_en timestamptz, hecho_por text, motivo text, cambios jsonb)
language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then
    raise exception 'Solo la administradora ve los cambios' using errcode = '42501';
  end if;
  if p_tabla not in ('reportes_diarios', 'tanqueos', 'viajes_material', 'preoperacionales') then
    raise exception 'Tabla sin historial de cambios: %', p_tabla using errcode = 'P0001';
  end if;
  return query
    select a.hecho_en, coalesce(p.nombre, 'El sistema'), a.motivo,
           (select coalesce(jsonb_object_agg(k, jsonb_build_object('antes', a.antes -> k, 'despues', a.despues -> k)), '{}')
              from jsonb_object_keys(coalesce(a.despues, '{}')) k)
      from auditoria a
      left join perfiles p on p.id = a.hecho_por
     where a.tabla = p_tabla and a.registro_id = p_id
     order by a.hecho_en desc, a.id desc;
end $$;

grant execute on function public.cambios_reporte(text, uuid) to authenticated;
