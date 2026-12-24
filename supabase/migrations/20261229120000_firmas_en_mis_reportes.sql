-- =============================================================================
-- S8 (pedido de Amilcar, 23-dic-2026): en Mis reportes la persona ve cuáles de
-- sus reportes no tienen firma, y en los demás ve la firma.
--
-- Control diario: 1 el operario, 2 la obra. Preoperacional: 1 quien lo hizo.
-- Viaje y tanqueo: 1 quien recibe, 2 quien lo reporta.
-- =============================================================================

-- Interna: la usa mis_reportes, que ya filtró lo propio.
create function public.firmas_de_reporte(p_tipo text, p_client_id uuid)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_agg(jsonb_build_object(
           'orden', o.orden,
           -- La firma cuenta desde que se hizo, aunque la imagen no haya llegado.
           'firmado', a.id is not null
                      or (o.orden = 1 and c.operario_firmado_en is not null)
                      or (o.orden = 2 and c.representante_firmado_en is not null),
           'nombre', case when o.orden = 2 then c.representante_nombre end,
           'adjunto_id', a.id) order by o.orden)
    from generate_series(1, case p_tipo when 'preoperacional' then 1 else 2 end) as o(orden)
    left join adjuntos a
      on a.entidad_client_id = p_client_id and a.categoria = 'firma' and a.orden = o.orden
     and a.entidad::text = case p_tipo when 'control_diario' then 'reporte_diario' when 'viaje' then 'viaje_material' else p_tipo end
    left join reportes_diarios c on p_tipo = 'control_diario' and c.client_id = p_client_id
$$;

-- Igual que en 20261227120000, con las firmas.
create or replace function public.mis_reportes(p_dias int default 60)
returns jsonb language sql stable security definer set search_path = public as $$
  with r as (
    select 'control_diario' as tipo, c.client_id, c.fecha, c.capturado_en, c.equipo_id, c.obra_id, c.estado, c.motivo_revision,
           coalesce(nullif(trim(c.recibo), ''), 'H-' || lpad(c.numero::text, 4, '0')) as recibo,
           jsonb_build_object('lectura_inicial', c.lectura_inicial, 'lectura_final', c.lectura_final, 'trabajado', c.trabajado,
                              'hubo_standby', c.hubo_standby, 'observaciones', c.observaciones,
                              'hecho_en_oficina', c.hecho_por is not null) as datos
      from reportes_diarios c where c.operador_id = auth.uid() and c.fecha >= fecha_local(now()) - p_dias
    union all
    select 'preoperacional', p.client_id, p.fecha, p.capturado_en, p.equipo_id, p.obra_id, p.estado, p.motivo_revision, null,
           jsonb_build_object('concepto', p.concepto, 'lectura_inicial', p.lectura_inicial)
      from preoperacionales p where p.operador_id = auth.uid() and p.fecha >= fecha_local(now()) - p_dias
    union all
    select 'viaje', v.client_id, v.fecha, v.capturado_en, v.equipo_id, v.obra_id, v.estado, v.motivo_revision,
           coalesce(nullif(trim(v.recibo), ''), 'V-' || lpad(v.numero::text, 4, '0')),
           jsonb_build_object('material', coalesce(m.nombre, v.material_otro), 'm3', v.m3, 'origen', v.cantera,
                              'destino', v.punto_descargue, 'observaciones', v.observaciones)
      from viajes_material v left join materiales m on m.id = v.material_id
     where v.conductor_id = auth.uid() and v.fecha >= fecha_local(now()) - p_dias
    union all
    select 'tanqueo', t.client_id, t.fecha, t.capturado_en, t.equipo_id, t.obra_id, t.estado, t.motivo_revision,
           coalesce(nullif(trim(t.recibo), ''), 'T-' || lpad(t.numero::text, 4, '0')),
           jsonb_build_object('combustible', t.combustible, 'galones', t.galones, 'precio_galon', t.precio_galon,
                              'valor_cop', t.valor_cop, 'lectura', t.lectura, 'ciudad', t.ciudad)
      from tanqueos t where t.despachado_por = auth.uid() and t.fecha >= fecha_local(now()) - p_dias
  ), ultimos as (select * from r order by fecha desc, capturado_en desc limit 300)
  select coalesce(jsonb_agg(jsonb_build_object(
           'tipo', u.tipo, 'client_id', u.client_id, 'fecha', u.fecha, 'capturado_en', u.capturado_en,
           'equipo', e.codigo, 'unidad', e.unidad, 'obra', o.nombre, 'recibo', u.recibo, 'estado', u.estado,
           'nota_correccion', nota_correccion(u.estado, u.motivo_revision),
           'firmas', firmas_de_reporte(u.tipo, u.client_id)) || u.datos
         order by u.fecha desc, u.capturado_en desc), '[]')
    from ultimos u
    left join equipos e on e.id = u.equipo_id
    left join obras o on o.id = u.obra_id
   where exists (select 1 from perfiles where id = auth.uid() and activo)
$$;

-- Una firma hecha en la pantalla del panel la sube la administradora: el
-- operador también puede ver las de sus propios controles.
create policy ver_firma_de_mi_control on public.adjuntos for select to authenticated
  using (categoria = 'firma' and entidad = 'reporte_diario'
         and exists (select 1 from public.reportes_diarios r
                      where r.client_id = entidad_client_id and r.operador_id = auth.uid()));
