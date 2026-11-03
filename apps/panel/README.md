# Panel de la administradora

React + Vite + TypeScript + Tailwind 4, TanStack Query, react-hook-form + Zod. Lee la misma base que la app de campo; la seguridad la pone RLS (la administradora ve todo, el campo solo lo suyo).
Contexto: [`../../CLAUDE.md`](../../CLAUDE.md).

## Correr en local

```bash
npm install
cp .env.example .env.local     # apunta a dev; para el Supabase local, use API_URL y PUBLISHABLE_KEY de `supabase status`
npm run dev                    # http://localhost:5173
```

Comprobaciones (las mismas del CI):

```bash
npm run typecheck && npm run lint && npm test && npm run build
```

## Entrar

Igual que el campo: usuario sin correo (`<usuario>@hyn.local` por dentro). Solo entra el rol `admin`; otro rol ve un aviso y el botón Salir.
La administradora se crea con `supabase/scripts/crear_admin.ts`, y su clave se cambia con `cambiar_clave.ts`.

## Qué hay (HU-21)

- Reportes de control diario con filtros por tipo, obra, equipo, persona y fechas. Los filtros viajan en la URL, así que un enlace se puede compartir.
- 50 por página.
- **Exportar a Excel** genera el `.xlsx` en el navegador con lo filtrado, hasta 10 000 reportes.
- Un tipo de reporte nuevo (preoperacional en S3) se suma en `TIPOS_REPORTE` (`src/features/reportes/filtros.ts`).

## Tipos de la base

`src/lib/database.types.ts` se genera; no se edita a mano (comando en `CLAUDE.md`). El CI falla si no coincide con las migraciones.

## Vercel

- Root Directory: `apps/panel`.
- Framework: Vite.
- Variables `VITE_*` (ver `.env.example`): Preview → dev, Production → prod. Tipo normal, **no Sensitive**: son públicas y Vercel no deja editar una Sensitive con prefijo `VITE_` (hay que borrarla y crearla de nuevo). Vite las mete en el build: si cambian, redeploy sin caché.
- `vercel.json` manda toda ruta a `index.html` (rutas de React Router).
- **Vista previa:** cada rama distinta de `main` que cambie algo en `apps/panel` se despliega contra dev (Deployments → filtrar por la rama). Si la rama no toca `apps/panel`, Vercel la salta. El dominio principal es producción (prod): para probar con datos de dev, use la vista previa o `npm run dev`.
- Las ramas de S1 y `s2/t-03-ci`/`s2/arranque` fallan en Vercel con `vite: command not found`: son anteriores al panel. No importa; se pueden borrar.
