-- =============================================================================
-- HU-36 (S7): "Obra" como origen de un viaje
--
-- Cuando el origen dice "Obra", el material sale de la misma obra de la volqueta
-- (residuo de excavación, por ejemplo; aclarado por Amilcar el 22-dic-2026). En la
-- cuenta de cobro sale con el nombre de esa obra: si no, el valor de un recorrido
-- de una obra se propondría para los de otra. Solo cambia la vista.
-- =============================================================================

create or replace view public.viajes_por_cobrar with (security_invoker = true) as
  select v.id, v.equipo_id, v.obra_id, v.fecha, v.recibo, v.m3, v.estado, v.cuenta_id, v.capturado_en,
         case when o.id is not null and lugar_normal(v.cantera) in ('OBRA', 'LA OBRA', 'MISMA OBRA', 'LA MISMA OBRA')
              then 'OBRA ' || lugar_normal(o.nombre)
              else lugar_normal(v.cantera) end as origen,
         lugar_normal(coalesce(nullif(trim(v.punto_descargue), ''), o.nombre)) as destino,
         coalesce(m.nombre, v.material_otro) as material
    from viajes_material v
    left join obras o on o.id = v.obra_id
    left join materiales m on m.id = v.material_id;
