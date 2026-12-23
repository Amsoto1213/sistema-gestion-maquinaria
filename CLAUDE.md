# Sistema de Gestión de Maquinaria — H&N Constructores

Operadores, conductores de volqueta y el encargado de combustible reportan desde su celular, con o sin señal; la administradora lo ve consolidado en un panel web. Cliente: H&N Constructores (Cartagena). Desarrollador único: Amilcar (PO, SM y dev).

- Backlog, criterios de aceptación, ADR y plan: `docs/fase1-backlog.md`
- Modelo de datos y reglas del servidor: `docs/modelo-datos.md`
- Alcance del sprint en curso: `docs/sprints/S<n>.md` ← leer primero
- Reglas de interfaz para toda pantalla nueva (botones fijos, filtros automáticos): `docs/guia-ui.md`
- Montar desde cero un proyecto de Supabase (el de H&N): `docs/montar-supabase-hyn.md` y `supabase/scripts/montar_proyecto.sh`

## Estructura

```
apps/campo/     Flutter (Android primero): supabase_flutter, drift, workmanager
apps/panel/     React + Vite + TypeScript + Tailwind 4, TanStack Query, react-hook-form + Zod
supabase/
  migrations/   esquema versionado (fuente de verdad)
  seed.sql      datos solo para desarrollo local
  tests/        pruebas SQL de reglas y RLS
  functions/    Edge Functions (subir-adjunto, adjunto-url)
  scripts/      generadores, importador de la codificación, crear_admin, montar_proyecto.sh
docs/
```

## Comandos

```bash
supabase start                      # Postgres local (Docker)
supabase db reset                   # aplica migraciones + seed.sql
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/modelo_test.sql
supabase gen types typescript --local --schema public > apps/panel/src/lib/database.types.ts   # el CI falla si difiere (CLI 2.120.0)
supabase migration new <nombre>     # nunca editar una migración ya aplicada en dev o prod
cd apps/panel && npm run typecheck && npm run lint && npm test && npm run build   # panel
```

## Reglas del dominio (no romper)

1. **Reenviar no duplica.** Todo reporte de campo lleva `client_id` (UUID generado en el celular). Inserte con `on conflict (client_id) do nothing`; el preoperacional va por `rpc('enviar_preoperacional')`.
2. **El servidor manda.** Persona, obra, equipo y fecha los fija el trigger `t10_contexto` desde la asignación vigente. El cliente los manda solo como respaldo. **La obra es la de la máquina** (`ubicaciones_equipo`) y se asignan operadores a máquinas, no máquinas a operadores; nadie elige la obra en el celular, tampoco el conductor de volqueta. Única excepción: el tanqueo a **Bodega** no tiene máquina, y el encargado escoge la obra.
3. **Nunca rechazar un reporte de campo por regla de negocio.** Se guarda con `estado = 'a_revisar'` y `motivo_revision`. Un reporte hecho sin señal que se rechaza es un dato perdido.
4. **Offline first.** La app escribe primero en SQLite (drift) y una cola envía. Sin red usa lo que trajo `rpc('datos_campo')`. Fotos < 500 KB; se borran del celular solo cuando el servidor confirma.
5. **Fotos en Supabase Storage** (bucket privado `evidencias`) por la Edge Function `subir-adjunto`; el panel las ve con URL temporal de `adjunto-url`. La base guarda `ruta_storage`, nunca URLs de descarga. Respaldo al NAS de la oficina (ADR-03, decidido el 16-dic-2026: Supabase por encima de SharePoint).
6. **Login sin correo.** Auth usa un correo sintético `<usuario>@hyn.local` (parámetro `dominio_usuarios`). La persona solo ve su usuario.
7. **Concepto del preoperacional:** NO APTO si hay un crítico en M, RESTR. si hay otro M, APTO si no. Se calcula en el celular (bloqueo sin señal) y en el servidor (verdad).

## Convenciones

- Dominio en español y snake_case en la base (`reportes_diarios`, `capturado_en`). En Dart y TS: nombres de dominio en español, términos técnicos en inglés (`ReporteDiarioRepository`).
- Fechas: `timestamptz` siempre; la "fecha" de un reporte es la de Colombia (`fecha_local()`).
- Funciones SQL nuevas: `set search_path = public`, y `grant execute ... to authenticated` explícito solo para las que expone la API (por defecto nadie las ejecuta).
- Cada tabla nueva: RLS activo + políticas + prueba en `supabase/tests/`.
- Nunca la service role key en `apps/`. Solo en Edge Functions y CI.
- Commits: Conventional Commits en español (`feat(campo): control diario sin conexión (HU-11)`). Una rama por historia: `s1/hu-11-control-diario`.
- Textos de la app: frases cortas, sin tecnicismos, pensadas para un Android de gama baja bajo el sol.

## Cómo trabajar un sprint

1. Leer `docs/sprints/S<n>.md` y los criterios de cada historia en `docs/fase1-backlog.md`.
2. Proponer el plan por historia y esperar visto bueno antes de escribir código.
3. Una historia a la vez: rama → código + pruebas → `supabase db reset` + pruebas SQL en verde → PR.
4. Una historia está hecha cuando cumple la Definition of Done (sección 5 del backlog).
5. Si el modelo de datos necesita cambiar, se hace con una migración nueva y se actualiza `docs/modelo-datos.md` en el mismo PR.
