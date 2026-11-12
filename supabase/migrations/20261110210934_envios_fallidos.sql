-- =============================================================================
-- Avisos de envíos fallidos (S2, alcance agregado por la PO el 3-nov-2026)
--
-- Si el servidor rechaza un reporte, ese reporte no existe en la base y el panel
-- no se entera. El celular manda entonces un aviso aparte, a esta tabla, que no
-- tiene las reglas del reporte: quién, qué tipo, el error, en qué intento va y una
-- copia de lo que la persona llenó (si el celular se pierde, el dato no).
--
-- Una fila por reporte (client_id del reporte); cada rechazo la actualiza.
-- No se marca "resuelto" a mano: la vista envios_sin_resolver solo muestra los
-- avisos cuyo reporte todavía no llegó a su tabla.
-- =============================================================================

create table public.envios_fallidos (
  client_id        uuid primary key,              -- el del reporte rechazado
  tipo             text not null check (tipo <> ''),  -- tipo de la cola del celular (p. ej. reporte_diario)
  perfil_id        uuid not null references public.perfiles (id),
  equipo_id        uuid references public.equipos (id),  -- de la asignación vigente, lo fija el servidor
  obra_id          uuid references public.obras (id),
  error            text not null,
  intentos         int not null check (intentos >= 1),
  detenido         boolean not null default false,       -- llegó al tope: el celular ya no reintenta solo
  datos            jsonb not null default '{}',          -- lo que la persona llenó (payload de la cola)
  capturado_en     timestamptz not null,
  primer_aviso_en  timestamptz not null default now(),
  ultimo_aviso_en  timestamptz not null default now()
);
create index ef_ultimo_aviso_idx on public.envios_fallidos (ultimo_aviso_en desc);

-- El servidor manda (regla 2): persona y contexto salen de la sesión y la asignación.
create function public.fijar_contexto_envio_fallido()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.perfil_id := coalesce(auth.uid(), new.perfil_id);
    select a.equipo_id, a.obra_id into new.equipo_id, new.obra_id
      from asignaciones a
     where a.perfil_id = new.perfil_id and a.vigencia @> new.capturado_en
     limit 1;
    new.primer_aviso_en := now();
  else
    -- Lo que identifica el aviso no cambia con los reintentos.
    new.client_id       := old.client_id;
    new.perfil_id       := old.perfil_id;
    new.equipo_id       := old.equipo_id;
    new.obra_id         := old.obra_id;
    new.primer_aviso_en := old.primer_aviso_en;
    -- intentos y detenido sí cambian: tras "Reintentar" en el celular vuelven a 1 y false.
  end if;
  new.ultimo_aviso_en := now();
  return new;
end $$;

create trigger t10_contexto before insert or update on public.envios_fallidos
  for each row execute function public.fijar_contexto_envio_fallido();

-- RLS: cada persona de campo escribe solo los suyos; la administradora los lee todos.
alter table public.envios_fallidos enable row level security;
revoke all on public.envios_fallidos from anon;

create policy ver_propio_o_admin on public.envios_fallidos for select to authenticated
  using (perfil_id = auth.uid() or public.es_admin());
create policy campo_avisa on public.envios_fallidos for insert to authenticated
  with check (public.mi_rol() in ('operador', 'volquetero', 'combustible') and perfil_id = auth.uid());
create policy campo_actualiza on public.envios_fallidos for update to authenticated
  using (perfil_id = auth.uid()) with check (perfil_id = auth.uid());

-- Avisos cuyo reporte todavía no llegó. security_invoker: aplica la RLS de quien
-- consulta (la administradora ve todo; un operador, solo lo suyo).
create view public.envios_sin_resolver with (security_invoker = true) as
select ef.client_id, ef.tipo, ef.error, ef.intentos, ef.detenido, ef.datos,
       ef.capturado_en, ef.primer_aviso_en, ef.ultimo_aviso_en,
       ef.perfil_id, p.nombre as operador_nombre, p.usuario as operador_usuario,
       ef.equipo_id, e.codigo as equipo_codigo,
       ef.obra_id, o.nombre as obra_nombre
  from public.envios_fallidos ef
  join public.perfiles p on p.id = ef.perfil_id
  left join public.equipos e on e.id = ef.equipo_id
  left join public.obras o on o.id = ef.obra_id
 where not exists (select 1 from public.reportes_diarios r where r.client_id = ef.client_id)
   and not exists (select 1 from public.preoperacionales r where r.client_id = ef.client_id)
   and not exists (select 1 from public.tanqueos r where r.client_id = ef.client_id)
   and not exists (select 1 from public.viajes_material r where r.client_id = ef.client_id)
   and not exists (select 1 from public.solicitudes_combustible r where r.client_id = ef.client_id);

revoke all on public.envios_sin_resolver from anon;
grant select on public.envios_sin_resolver to authenticated;
