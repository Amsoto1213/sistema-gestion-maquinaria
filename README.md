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

## Probar la base sin Supabase

```bash
createdb hn
psql -d hn -f supabase/tests/_supabase_stub.sql
for f in supabase/migrations/*.sql; do psql -d hn -v ON_ERROR_STOP=1 -f "$f"; done
psql -d hn -f supabase/seed.sql
psql -d hn -v ON_ERROR_STOP=1 -f supabase/tests/modelo_test.sql
```

## Regenerar las plantillas del preoperacional

```bash
python supabase/scripts/generar_datos_referencia.py Formato_Preoperacional.xlsx supabase/migrations/<timestamp>_plantillas_vN.sql
```

Para un formato nuevo: subir `version`, desactivar la anterior en la misma migración. Lo ya enviado conserva su versión.
