-- =============================================================================
-- R1 · Flota por obra con sus máquinas (pedido de Amilcar, 17-dic-2026)
--
-- Además de contar las máquinas de cada obra por estado, cada fila trae la lista
-- `maquinas` (código, tipo, estado, operador). La columna nueva tiene formato
-- "detalle" con sus propias columnas: el panel la abre por obra y el Excel la
-- saca en una hoja aparte. Cambia el tipo que devuelve: se borra y se recrea.
-- =============================================================================

drop function public.resumen_r1_flota_por_obra(date, date, int);

create function public.resumen_r1_flota_por_obra(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, apto bigint, restringido bigint, no_apto bigint, varado_mant bigint, total bigint, maquinas jsonb)
language sql stable set search_path = public as $$
  select o.nombre,
         count(*) filter (where e.estado = 'operativo'),
         count(*) filter (where e.estado = 'restringido'),
         count(*) filter (where e.estado = 'no_apto'),
         count(*) filter (where e.estado in ('varado', 'mantenimiento', 'fuera_servicio')),
         count(*),
         jsonb_agg(jsonb_build_object(
             'codigo', e.codigo,
             'tipo', te.nombre,
             'estado', case e.estado when 'operativo' then 'Apto' when 'restringido' then 'Restringido'
                                     when 'no_apto' then 'No apto' when 'varado' then 'Varado'
                                     when 'mantenimiento' then 'En taller' else 'Fuera de servicio' end,
             'operador', pf.nombre)
           order by case e.estado when 'no_apto' then 1 when 'restringido' then 2 when 'varado' then 3
                                  when 'mantenimiento' then 4 when 'fuera_servicio' then 5 else 6 end, e.codigo)
    from obras o
    join ubicaciones_equipo u on u.obra_id = o.id and u.vigencia @> now()
    join equipos e on e.id = u.equipo_id and e.activo
    join tipos_equipo te on te.codigo = e.tipo
    left join asignaciones a on a.equipo_id = e.id and a.vigencia @> now()
    left join perfiles pf on pf.id = a.perfil_id
   where o.activa
   group by o.nombre
   order by count(*) filter (where e.estado = 'no_apto') desc, o.nombre
$$;

update public.resumenes set columnas = columnas || '[
  {"campo": "maquinas", "titulo": "Máquinas", "formato": "detalle", "columnas": [
    {"campo": "codigo", "titulo": "Equipo", "formato": "texto"},
    {"campo": "tipo", "titulo": "Tipo", "formato": "texto"},
    {"campo": "estado", "titulo": "Estado", "formato": "texto"},
    {"campo": "operador", "titulo": "Operador", "formato": "texto"}]}]'::jsonb
 where clave = 'r1_flota_por_obra';
