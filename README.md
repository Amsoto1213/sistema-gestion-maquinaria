# Gestión de Maquinaria · H&N Constructores

App de campo (Flutter, sin conexión) + panel de la administradora (React) sobre Supabase.
Contexto para desarrollo asistido: [`CLAUDE.md`](CLAUDE.md). Modelo de datos: [`docs/modelo-datos.md`](docs/modelo-datos.md).

## Reinicio desde cero (una sola vez)

En el repositorio actual, para conservar el historial y la conexión con Vercel:

```bash
git checkout main && git pull
git tag legacy-formularios-v0 && git push origin legacy-formularios-v0   # lo anterior queda consultable
git checkout -b reinicio
git rm -r -q .                       # vacía el árbol (el historial y el tag se conservan)
# copiar aquí el contenido de este esqueleto
git add . && git commit -m "chore: reinicio del proyecto con el modelo de datos de Fase 1"
git push -u origin reinicio          # PR → main
```

En Vercel: pausar los deploys automáticos hasta que exista `apps/panel` (S2) y entonces fijar Root Directory = `apps/panel`.

En Supabase: el proyecto actual (esquema v0.1.x) pasa a ser **dev** si no tiene datos reales; `supabase db reset --linked` lo deja con el esquema nuevo. Para **prod**, un proyecto nuevo antes del piloto.

## Supabase: dev y prod (T-01)

| | **dev** | **prod** |
|---|---|---|
| Ref (no es secreto) | `kxlwjhpuyesohliwuqwk` | `ejtwjbsqfbzvkoavuiba` |
| Región | us-east-1 | us-east-2 |
| Datos | De prueba (seed, "Obra Prueba", usuarios de prueba) | Reales de H&N: nada de seed |
| Cómo recibe cambios | `db reset --linked` o `db push` | **Solo `db push`** de migraciones ya probadas |

**Regla de seguridad:** el CLI apunta a un solo proyecto a la vez (el "vinculado", en `supabase/.temp/`). Déjelo
siempre vinculado a **dev**. Para prod: vincular, `db push --dry-run`, `db push`, y volver a vincular dev
**de inmediato**. Nunca correr `db reset` ni `modelo_test.sql` con prod vinculado (el reset la borra; las pruebas
asumen el seed). Antes de cualquier comando destructivo: `cat supabase/.temp/project-ref`.

El token de acceso del CLI (Account → Access Tokens) debe tener alcance sobre la organización o sobre ambos
proyectos; un token limitado a un proyecto no ve el otro (error 403 al vincular).

Estado de prod (al cierre de S2): las 9 migraciones de `reinicio` aplicadas con `db push` (22 tablas, todas con RLS,
5 plantillas con 234 ítems y 92 críticos, job `novedades-vencidas`), sin seed, con los 21 equipos y 19 operadores
reales en "Obra Prueba". Falta la migración `envios_fallidos` (S2) y la administradora. Nadie lo usa todavía.
Detalle en `docs/sprints/S2-review.md`.

Dos proyectos Supabase, el mismo esquema versionado en `supabase/migrations/`:

- **dev**: para desarrollo y para correr `modelo_test.sql`. Lleva `seed.sql` (datos de prueba).
- **prod**: se reconstruye solo desde el repo, sin `seed.sql` y sin pasos manuales.

```bash
# Una vez por máquina: ref del proyecto (no es secreto, está en la URL del dashboard)
supabase link --project-ref <ref-dev>

# Tras cada migración nueva
supabase db reset --linked        # aplica migraciones + seed en dev; ¡borra los datos de dev!
psql "$DEV_DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/modelo_test.sql

# Publicar a prod (sin seed, sin pasos manuales)
supabase link --project-ref <ref-prod>
supabase db push
```

`DEV_DB_URL` sale de `supabase status` o del dashboard (Project Settings → Database). Nunca se commitea: va en variables de entorno locales o en secrets de CI. La service role key de cualquiera de los dos proyectos nunca entra a `apps/`; solo a Edge Functions y a scripts que corres tú en local (ver `supabase/scripts/`).

`supabase/config.toml` fija `major_version = 17`: si el proyecto dev o prod corre otra versión de Postgres, ajustar aquí para que coincida (`supabase link` avisa si no calzan).

## Llaves y variables

- **`.env.example`** (en Git): refs, URLs y claves *publicables* de dev y prod. Las publicables no son secretas: van dentro de cada APK y las protege RLS.
- **`.env.local`** (local, ignorado por Git, permisos 600): copia de `.env.example` con la service role key de **dev**. La de **prod** no se guarda en ningún archivo: se obtiene con un token cuando hace falta (instrucciones en `.env.example`).
- **`apps/campo/dart_defines.dev.json` / `.prod.json`** (en Git, solo valores públicos): `flutter run --release --dart-define-from-file=dart_defines.dev.json`.
- **Secretos del repo en GitHub:** `SUPABASE_URL_DEV` y `SUPABASE_PUBLISHABLE_KEY_DEV` (el CI compila el APK de dev). No hay `_PROD`.
- **Nunca** en Git ni en `apps/`: la service role key y el token del CLI. El token se genera en Account → Access Tokens con alcance a la organización (uno limitado a un proyecto no ve el otro) y se revoca al terminar.

```bash
set -a; source .env.local; set +a        # carga DEV_* y PROD_* en esta terminal
```

Estado del Sprint 1 y traspaso al siguiente: [`docs/sprints/S1-review.md`](docs/sprints/S1-review.md).

## CI (GitHub Actions)

Un solo workflow, `.github/workflows/ci.yml`. Detecta qué cambió y corre solo lo que toca:

| Job | Corre si cambia | Qué hace |
|---|---|---|
| `base-de-datos` | `supabase/**` o los tipos | Migraciones + seed + `modelo_test.sql` sobre Postgres 16; falla si `apps/panel/src/lib/database.types.ts` no coincide con las migraciones |
| `panel` | `apps/panel/**` | Tipos, lint, Vitest y build del panel |
| `analizar-y-probar` | `apps/campo/**` | `flutter analyze` y `flutter test` |
| `build-apk` | tras el anterior | APK de dev como artefacto (14 días); en `main`, también el de prod (30 días) |
| `ci-ok` | siempre | Falla si alguno de los anteriores falló |

Si cambia el esquema: regenerar los tipos con el comando de `CLAUDE.md`. El CLI de Supabase va fijo en la versión 2.120.0 (otra versión formatea distinto); al subirla, regenerar el archivo en el mismo PR.

**Un PR en rojo no se bloquea.** La protección de rama no está disponible en el plan gratuito de GitHub para repos privados (decisión del 27-oct-2026: se acepta; la regla es no fusionar con `ci-ok` en rojo). Si se pasa a GitHub Pro: Settings → Branches → exigir PR y el check `ci-ok`.

**Vercel (panel):** Root Directory = `apps/panel`, framework Vite, variables `VITE_*` por entorno (Preview → dev, Production → prod). Detalle en [`apps/panel/README.md`](apps/panel/README.md). **Hay que quitar el *Ignored Build Step*** que se usó antes de existir el panel (`test ! -f apps/panel/package.json`; Settings → Git → Automatic). Con Root Directory = `apps/panel` ese comando corre dentro de esa carpeta, no encuentra `apps/panel/package.json` y Vercel saltaría **todos** los builds.

## Levantar Supabase en local (Docker)

```bash
supabase start                      # Postgres + Auth + Storage + Studio en Docker
supabase db reset                   # aplica migraciones + seed.sql
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 \
  -f supabase/tests/modelo_test.sql
supabase stop                       # al terminar
```

## Probar la base sin Supabase

```bash
createdb hn
psql -d hn -f supabase/tests/_supabase_stub.sql
for f in supabase/migrations/*.sql; do psql -d hn -v ON_ERROR_STOP=1 -f "$f"; done
psql -d hn -f supabase/seed.sql
psql -d hn -v ON_ERROR_STOP=1 -f supabase/tests/modelo_test.sql
```

## Cargar el maestro de equipos y operadores (HU-07)

Lee la pestaña `EQUIPOS` de `Formato_Preoperacional.xlsx`, crea equipos, usuarios de Auth,
perfiles y asignaciones a la obra. Se puede repetir sin duplicar; no cambia la clave de un
usuario que ya existe.

```bash
cd supabase/scripts && npm install
# Solo reporte, sin escribir en Supabase:
node --experimental-strip-types importar_maestro.ts --xlsx ../../Formato_Preoperacional.xlsx --obra "Obra Prueba" --dry-run
# Cargar (la service role key va solo en el entorno, nunca en el repo):
SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=... \
  node --experimental-strip-types importar_maestro.ts --xlsx ../../Formato_Preoperacional.xlsx --obra "Obra Prueba"
npm test    # pruebas de la lógica pura
```

Salidas en `supabase/scripts/salida/` (fuera de Git): `inconsistencias.md` para H&N y
`credenciales_<fecha>.csv` con usuario y clave inicial de los usuarios nuevos, para entregarlos en persona.
Serie duplicada (MN-04 / RC-03): se cargan ambos sin serie y se reporta. Volqueta → rol `volquetero`; el resto → `operador`.

## Cambiar la clave de un usuario de campo

Los correos son sintéticos (`usuario@hyn.local`) y no reciben mensajes, así que "recuperar por correo"
no sirve. Hasta que llegue el restablecimiento desde el panel (HU-03, S6), la clave se fija con la Admin API:

```bash
cd supabase/scripts
export SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=...   # solo en esta terminal
node --experimental-strip-types cambiar_clave.ts --usuario fredy                  # genera una de 8 caracteres
node --experimental-strip-types cambiar_clave.ts --usuario fredy --clave Abc12345 # o la que usted elija
node --experimental-strip-types cambiar_clave.ts --usuario fredy --dry-run        # solo verifica que existe
```

La clave se muestra una sola vez en la terminal y no se guarda en ningún archivo. Mínimo 6 caracteres, sin espacios.
Deja `debe_cambiar_clave = true` para cuando la app lo use (HU-03).

## Regenerar las plantillas del preoperacional

```bash
python supabase/scripts/generar_datos_referencia.py Formato_Preoperacional.xlsx supabase/migrations/<timestamp>_plantillas_vN.sql
```

Para un formato nuevo: subir `version`, desactivar la anterior en la misma migración. Lo ya enviado conserva su versión.
