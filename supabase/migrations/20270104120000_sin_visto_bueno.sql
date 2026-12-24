-- Los preoperacionales ya no llevan Vo.Bo. (decisión de Amilcar, 24-dic-2026).
--
-- El resumen R6 deja de contarlos como atraso: solo mira la firma de la obra en
-- los controles diarios. Lo ya guardado (preoperacionales.vobo_*, firmas) no se
-- toca. dar_vobo_preoperacionales y tablero_hoy() -> 'vobo_pendientes' se quedan
-- por ahora: el panel publicado los usa hasta que salga el nuevo.
drop function public.resumen_r6_disciplina_vobo(date, date, int);
create function public.resumen_r6_disciplina_vobo(p_desde date, p_hasta date, p_dia_inicio int)
returns table (obra text, controles int, controles_sin_firma int, firmados_tarde int, hay_atraso boolean)
language sql stable set search_path = public as $$
  with plazo as (select coalesce((param('plazo_firma_dias') #>> '{}')::int, 2) as dias),
  rd as (
    select r.obra_id, count(*)::int n,
           count(*) filter (where r.representante_firmado_en is null)::int sin,
           count(*) filter (where fecha_local(r.representante_firmado_en) > r.fecha + (select dias from plazo))::int tarde
      from reportes_diarios r
     where r.fecha between p_desde and p_hasta and r.estado <> 'anulado'
     group by r.obra_id)
  select coalesce(o.nombre, 'Sin obra'), rd.n, rd.sin, rd.tarde, rd.sin + rd.tarde > 0
    from rd left join obras o on o.id = rd.obra_id
   order by rd.sin desc, 1
$$;

update public.resumenes
   set nombre = 'Firmas de la obra',
       descripcion = 'Controles diarios sin la firma de la obra o firmados tarde',
       columnas = '[
  {"campo": "obra", "titulo": "Obra", "formato": "texto"},
  {"campo": "controles", "titulo": "Controles diarios", "formato": "numero", "total": true},
  {"campo": "controles_sin_firma", "titulo": "Sin firma", "formato": "numero", "total": true},
  {"campo": "firmados_tarde", "titulo": "Firmados tarde", "formato": "numero", "total": true},
  {"campo": "hay_atraso", "titulo": "Con atraso", "formato": "alerta"}]'::jsonb
 where clave = 'r6_disciplina_vobo';
