-- =============================================================================
-- Precio del galón obligatorio en el tanqueo (S5, decidido por Amilcar el 17-dic-2026)
--
-- El talonario de H&N siempre trae el valor unitario y el rendimiento (costo de
-- combustible por hora) lo necesita. El celular no deja guardar sin precio; si
-- aun así llega uno sin precio (una versión vieja de la app), se guarda a revisar:
-- nunca se rechaza un reporte de campo (regla 3).
-- =============================================================================

create or replace function public.reglas_tanqueo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.lectura is null and exists (
       select 1 from equipos e join tipos_equipo te on te.codigo = e.tipo
        where e.id = new.equipo_id and te.clase = 'mayor') then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'equipo mayor sin horómetro o km');
  end if;

  -- Con sesión de servicio (importaciones, pruebas) no se juzga el permiso ni el precio.
  if auth.uid() is not null and new.obra_id is not null
     and not (new.obra_id = any (obras_de_tanqueo(new.despachado_por, new.capturado_en))) then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'tanqueo fuera de sus obras autorizadas');
  end if;

  if auth.uid() is not null and new.precio_galon is null then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'sin precio del galón');
  end if;

  if new.entregado_a_id is not null and new.entregado_a_id = new.despachado_por then
    new.estado := 'a_revisar';
    new.motivo_revision := sumar_motivo(new.motivo_revision, 'despachó y recibió la misma persona');
  end if;
  return new;
end $$;
