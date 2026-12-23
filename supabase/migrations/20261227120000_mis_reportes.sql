-- =============================================================================
-- HU-40 (S8): cada persona ve los reportes que ha hecho y pide la corrección de
-- cualquiera: control diario, preoperacional, viaje y tanqueo, de hoy o de antes
--
-- Igual que en la HU-12, pedir no cambia lo reportado: lo deja "a revisar" con
-- la nota, y la administradora lo corrige en el panel. pedir_correccion (solo el
-- control de hoy) se queda para las apps anteriores.
-- =============================================================================

-- La nota de quien pidió la corrección; null si está a revisar por otra cosa.
create function public.nota_correccion(p_estado public.estado_reporte, p_motivo text)
returns text language sql immutable set search_path = public as $$
  select case when p_estado = 'a_revisar' then substring(p_motivo from '^(?:El operador pide|Pide) corrección: (.*)$') end
$$;

-- Lo que hizo quien entró en los últimos días, del más nuevo al más viejo. Lo
-- anulado también sale: así sabe qué pasó con su reporte.
create function public.mis_reportes(p_dias int default 60)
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
           'nota_correccion', nota_correccion(u.estado, u.motivo_revision)) || u.datos
         order by u.fecha desc, u.capturado_en desc), '[]')
    from ultimos u
    left join equipos e on e.id = u.equipo_id
    left join obras o on o.id = u.obra_id
   where exists (select 1 from perfiles where id = auth.uid() and activo)
$$;
grant execute on function public.mis_reportes(int) to authenticated;

create function public.pedir_correccion_de(p_tipo text, p_client_id uuid, p_nota text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_tabla  text := case p_tipo when 'control_diario' then 'reportes_diarios' when 'preoperacional' then 'preoperacionales'
                               when 'viaje' then 'viajes_material' when 'tanqueo' then 'tanqueos' end;
  v_quien  text := case p_tipo when 'viaje' then 'conductor_id' when 'tanqueo' then 'despachado_por' else 'operador_id' end;
  v_nota   text := nullif(trim(p_nota), '');
  v_estado estado_reporte;
begin
  if v_tabla is null then raise exception 'No se conoce ese tipo de reporte' using errcode = 'P0001'; end if;
  if not exists (select 1 from perfiles where id = auth.uid() and activo) then
    raise exception 'Usuario inactivo o sin perfil' using errcode = '42501';
  end if;
  execute format('select estado from public.%I where client_id = $1 and %I = $2 for update', v_tabla, v_quien)
    into v_estado using p_client_id, auth.uid();
  if v_estado is null then raise exception 'No se encontró su reporte' using errcode = '42501'; end if;
  if v_estado = 'anulado' then raise exception 'Ese reporte está anulado' using errcode = 'P0001'; end if;
  if v_nota is null or length(v_nota) < 5 then raise exception 'Escriba qué hay que corregir' using errcode = 'P0001'; end if;
  if length(v_nota) > 300 then raise exception 'La nota es muy larga (máximo 300 letras)' using errcode = 'P0001'; end if;
  perform set_config('app.motivo', 'Pedido de corrección', true);
  execute format('update public.%I set estado = ''a_revisar'', motivo_revision = $1 where client_id = $2', v_tabla)
    using case when p_tipo in ('control_diario', 'preoperacional') then 'El operador pide' else 'Pide' end || ' corrección: ' || v_nota, p_client_id;
  perform set_config('app.motivo', '', true);
end $$;
grant execute on function public.pedir_correccion_de(text, uuid, text) to authenticated;

-- Para el panel: quién pidió corregir qué, el reporte más viejo primero.
create function public.correcciones_pedidas()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not es_admin() then raise exception 'Solo la administradora ve los pedidos' using errcode = '42501'; end if;
  return (
    with r as (
      select 'control_diario' as tipo, id, fecha, operador_id as persona_id, equipo_id, nota_correccion(estado, motivo_revision) as nota
        from reportes_diarios where estado = 'a_revisar'
      union all
      select 'preoperacional', id, fecha, operador_id, equipo_id, nota_correccion(estado, motivo_revision) from preoperacionales where estado = 'a_revisar'
      union all
      select 'viajes', id, fecha, conductor_id, equipo_id, nota_correccion(estado, motivo_revision) from viajes_material where estado = 'a_revisar'
      union all
      select 'tanqueos', id, fecha, despachado_por, equipo_id, nota_correccion(estado, motivo_revision) from tanqueos where estado = 'a_revisar')
    select coalesce(jsonb_agg(jsonb_build_object('tipo', r.tipo, 'id', r.id, 'fecha', r.fecha, 'persona_id', r.persona_id,
                                                 'persona', p.nombre, 'equipo', e.codigo, 'nota', r.nota)
                              order by r.fecha, p.nombre, r.id), '[]')
      from r
      join perfiles p on p.id = r.persona_id
      left join equipos e on e.id = r.equipo_id
     where r.nota is not null);
end $$;
grant execute on function public.correcciones_pedidas() to authenticated;

-- Un viaje cobrado tampoco cambia sus m³ sin anular antes la cuenta.
create or replace function public.proteger_cobrado()
returns trigger language plpgsql set search_path = public as $$
declare
  v_fijos text[] := array['equipo_id', 'obra_id', 'fecha', 'lectura_inicial', 'lectura_final', 'cantera', 'punto_descargue', 'm3'];
  v_antes jsonb;
  v_despues jsonb;
begin
  if tg_op = 'INSERT' then
    new.cuenta_id := null;
    return new;
  end if;
  if old.cuenta_id is null or new.cuenta_id is distinct from old.cuenta_id then return new; end if;
  v_antes := to_jsonb(old);
  v_despues := to_jsonb(new);
  if (new.estado = 'anulado' and old.estado <> 'anulado')
     or exists (select 1 from unnest(v_fijos) k where v_antes -> k is distinct from v_despues -> k) then
    raise exception 'Este reporte va en la cuenta de cobro N.º %. Anule la cuenta para corregirlo.',
      (select numero from cuentas_cobro where id = old.cuenta_id) using errcode = 'P0001';
  end if;
  return new;
end $$;
