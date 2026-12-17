#!/usr/bin/env bash
# Monta desde cero un proyecto de Supabase para el sistema (p. ej. el de H&N,
# en la cuenta de la empresa). Deja el proyecto listo para el piloto:
#
#   1. Enlaza el repo con el proyecto.
#   2. Aplica todas las migraciones (esquema, RLS, plantillas FT-SST-001,
#      parámetros, bucket privado `evidencias`, flota de H&N). NO carga seed.sql:
#      eso es solo para desarrollo.
#   3. Publica las Edge Functions (subir-adjunto, adjunto-url, usuarios).
#   4. Cierra el registro público en Auth (los usuarios los crea la administradora).
#   5. Crea la administradora (crear_admin.ts).
#   6. Opcional: importa operadores y asignaciones desde la codificación de H&N;
#      cada máquina queda en la obra de su columna UBICACIÓN.
#   7. Deja en supabase/scripts/salida/<ref>/ las claves públicas para la app
#      y el panel, y las claves generadas de los usuarios (fuera de Git).
#
# Se puede repetir: lo ya aplicado no se vuelve a aplicar y los usuarios que
# existen no cambian de clave.
#
# Requisitos (en el equipo de quien lo corre, no en el CI):
#   - Supabase CLI 2.120 o más nuevo, Node 22+, `npm install` hecho en supabase/scripts.
#   - SUPABASE_ACCESS_TOKEN: token personal de la cuenta dueña del proyecto
#     (supabase.com/dashboard/account/tokens), o haber hecho `supabase login`.
#   - SUPABASE_DB_PASSWORD: la clave de la base que se puso al crear el proyecto.
#
# Uso (desde la raíz del repo):
#   SUPABASE_DB_PASSWORD=... supabase/scripts/montar_proyecto.sh \
#     --ref abcdefghijklmnopqrst \
#     --admin-usuario yomarys --admin-nombre "Yomarys ..." \
#     [--codificacion "ruta/MTO-CODIFICACION DE QUIPOS Y VEHICULOS.xlsx" [--obra "Obra para filas sin ubicación"]] \
#     [--panel-url https://panel.ejemplo.com] [--solo-revisar]
#
# --solo-revisar no cambia nada: muestra qué migraciones faltan y qué haría.
#
# La clave secreta (service role) solo vive en la memoria de este proceso:
# nunca se escribe en disco ni en el repo (CLAUDE.md).
set -euo pipefail

REF=""
ADMIN_USUARIO=""
ADMIN_NOMBRE=""
CODIFICACION=""
OBRA=""
PANEL_URL=""
SOLO_REVISAR=0
HOJA="COD EQUIPOS -VEHICULOS "

while [ $# -gt 0 ]; do
  case "$1" in
    --ref) REF="$2"; shift 2 ;;
    --admin-usuario) ADMIN_USUARIO="$2"; shift 2 ;;
    --admin-nombre) ADMIN_NOMBRE="$2"; shift 2 ;;
    --codificacion) CODIFICACION="$2"; shift 2 ;;
    --obra) OBRA="$2"; shift 2 ;;
    --hoja) HOJA="$2"; shift 2 ;;
    --panel-url) PANEL_URL="$2"; shift 2 ;;
    --solo-revisar) SOLO_REVISAR=1; shift ;;
    -h|--help) sed -n '2,36p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 1 ;;
  esac
done

falla() { echo "ERROR: $*" >&2; exit 1; }
paso() { printf '\n== %s\n' "$*"; }

RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$RAIZ"
[ -f supabase/config.toml ] || falla "Corra el script desde el repo (no encuentro supabase/config.toml)."

[ -n "$REF" ] || falla "Falta --ref (el Reference ID del proyecto, en Project Settings → General)."
echo "$REF" | grep -Eq '^[a-z]{20}$' || falla "--ref no parece un Reference ID (20 letras minúsculas)."
[ -n "${SUPABASE_DB_PASSWORD:-}" ] || falla "Falta SUPABASE_DB_PASSWORD (la clave de la base del proyecto)."
if [ "$SOLO_REVISAR" -eq 0 ]; then
  [ -n "$ADMIN_USUARIO" ] || falla "Falta --admin-usuario."
  [ -n "$ADMIN_NOMBRE" ] || falla "Falta --admin-nombre."
fi
if [ -n "$CODIFICACION" ]; then
  [ -f "$CODIFICACION" ] || falla "No encuentro la codificación: $CODIFICACION"
fi

# Proyectos que ya tienen datos reales: este script no es para ellos.
case "$REF" in
  kxlwjhpuyesohliwuqwk) falla "Ese es el proyecto de desarrollo. Para dev use 'supabase db push' a mano." ;;
esac

command -v supabase >/dev/null || falla "No encuentro la Supabase CLI (brew install supabase/tap/supabase)."
command -v node >/dev/null || falla "No encuentro Node."
[ -d supabase/scripts/node_modules ] || falla "Falta 'npm install' en supabase/scripts."

VERSION_CLI="$(supabase --version | tr -d '[:space:]')"
echo "Supabase CLI $VERSION_CLI · proyecto $REF"

paso "1. Enlazar el repo con el proyecto"
supabase link --project-ref "$REF" -p "$SUPABASE_DB_PASSWORD"

paso "2. Migraciones (local = repo, remote = proyecto)"
supabase migration list --linked -p "$SUPABASE_DB_PASSWORD"

if [ "$SOLO_REVISAR" -eq 1 ]; then
  echo
  echo "--solo-revisar: no se aplicó nada. Las filas sin valor en 'Remote' son las que faltan."
  supabase db push --linked --dry-run -p "$SUPABASE_DB_PASSWORD"
  exit 0
fi

supabase db push --linked --yes -p "$SUPABASE_DB_PASSWORD"

paso "3. Edge Functions"
for f in supabase/functions/*/; do
  nombre="$(basename "$f")"
  case "$nombre" in _*) continue ;; esac
  supabase functions deploy "$nombre" --project-ref "$REF" --use-api
done

paso "4. Auth: sin registro público"
TOKEN="${SUPABASE_ACCESS_TOKEN:-}"
if [ -n "$TOKEN" ]; then
  CUERPO='{"disable_signup": true'
  [ -n "$PANEL_URL" ] && CUERPO="$CUERPO, \"site_url\": \"$PANEL_URL\""
  CUERPO="$CUERPO}"
  curl -fsS -X PATCH "https://api.supabase.com/v1/projects/$REF/config/auth" \
    -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
    -d "$CUERPO" >/dev/null && echo "Registro público cerrado."
else
  echo "Sin SUPABASE_ACCESS_TOKEN no puedo tocar Auth. Hágalo a mano:"
  echo "  Authentication → Sign In / Providers → desactive 'Allow new users to sign up'."
fi

paso "5. Claves del proyecto"
CLAVES_JSON="$(supabase projects api-keys --project-ref "$REF" --reveal -o json)"
leer_clave() {
  # $1 = publishable | secret ; si no hay claves nuevas, cae a anon / service_role
  CLAVES_JSON="$CLAVES_JSON" node -e '
    const claves = JSON.parse(process.env.CLAVES_JSON);
    const tipo = process.argv[1];
    const nueva = claves.find((c) => c.type === tipo && c.api_key);
    const vieja = claves.find((c) => c.name === (tipo === "publishable" ? "anon" : "service_role"));
    process.stdout.write((nueva ?? vieja)?.api_key ?? "");
  ' "$1"
}
PUBLICA="$(leer_clave publishable)"
SECRETA="$(leer_clave secret)"
[ -n "$PUBLICA" ] && [ -n "$SECRETA" ] || falla "No pude leer las claves del proyecto."
URL="https://$REF.supabase.co"

SALIDA="supabase/scripts/salida/$REF"
mkdir -p "$SALIDA"
cat > "$SALIDA/dart_defines.prod.json" <<JSON
{
  "SUPABASE_URL": "$URL",
  "SUPABASE_PUBLISHABLE_KEY": "$PUBLICA",
  "DOMINIO_USUARIOS": "hyn.local"
}
JSON
cat > "$SALIDA/panel.env" <<ENV
VITE_SUPABASE_URL=$URL
VITE_SUPABASE_PUBLISHABLE_KEY=$PUBLICA
VITE_DOMINIO_USUARIOS=hyn.local
ENV
echo "Claves públicas en $SALIDA/ (la secreta no se guarda)."

paso "6. Administradora"
(
  cd supabase/scripts
  SUPABASE_URL="$URL" SUPABASE_SERVICE_ROLE_KEY="$SECRETA" \
    node --experimental-strip-types crear_admin.ts --usuario "$ADMIN_USUARIO" --nombre "$ADMIN_NOMBRE" \
    | tee "salida/$REF/admin.txt"
)
echo "La clave de la administradora quedó en $SALIDA/admin.txt. Entréguela y borre el archivo."

if [ -n "$CODIFICACION" ]; then
  paso "7. Operadores y asignaciones desde la codificación"
  RUTA_XLSX="$(cd "$(dirname "$CODIFICACION")" && pwd)/$(basename "$CODIFICACION")"
  (
    cd supabase/scripts
    set -- --xlsx "$RUTA_XLSX" --hoja "$HOJA" --salida "salida/$REF"
    [ -n "$OBRA" ] && set -- "$@" --obra "$OBRA"
    SUPABASE_URL="$URL" SUPABASE_SERVICE_ROLE_KEY="$SECRETA" \
      node --experimental-strip-types importar_maestro.ts "$@"
  )
fi

paso "8. Revisión"
supabase migration list --linked -p "$SUPABASE_DB_PASSWORD" | tail -n 5
supabase functions list --project-ref "$REF"

cat <<FIN

Listo. Falta, a mano:
  - App: copie $SALIDA/dart_defines.prod.json sobre apps/campo/dart_defines.prod.json
    en un PR (son valores públicos) y el CI saca el APK de prod al fusionar a main.
  - Panel: ponga los valores de $SALIDA/panel.env en Vercel (entorno Production).
  - Plan Pro y respaldo nocturno al NAS (base con pg_dump y bucket evidencias).
  - Borre $SALIDA/ cuando haya entregado las claves.
FIN
