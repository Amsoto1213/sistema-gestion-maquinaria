# Montar el Supabase de H&N

El proyecto de producción vive en una cuenta de Supabase **de H&N**, para que la
información de la empresa sea suya. Este documento dice cómo dejarlo listo desde
cero con `supabase/scripts/montar_proyecto.sh`.

## 1. Lo que hace H&N (una vez, en el navegador)

1. Crear la cuenta en supabase.com con un correo de la empresa (no personal) y una
   organización "H&N Constructores". Invitar a Amilcar como miembro (Developer o Admin).
2. Plan **Pro** para la organización: el gratis pausa el proyecto tras 7 días sin uso
   y no guarda respaldos.
3. **New project**: nombre `hyn-maquinaria`, región **South America (São Paulo)**,
   y una clave de base larga. Guardar la clave en el gestor de claves de la empresa.
4. Copiar el **Reference ID** (Project Settings → General).

## 2. Lo que hace Amilcar (en su Mac, desde la raíz del repo)

```bash
cd supabase/scripts && npm install && cd ../..
export SUPABASE_ACCESS_TOKEN=...      # supabase.com/dashboard/account/tokens
export SUPABASE_DB_PASSWORD=...       # la clave del paso 1.3

# Primero mirar sin cambiar nada:
supabase/scripts/montar_proyecto.sh --ref <REFERENCE_ID> --solo-revisar

# Montarlo:
supabase/scripts/montar_proyecto.sh --ref <REFERENCE_ID> \
  --admin-usuario yomarys --admin-nombre "Nombre de la administradora" \
  --codificacion "/ruta/MTO-CODIFICACION DE QUIPOS Y VEHICULOS.xlsx" \
  --panel-url https://<dominio-del-panel>
```

El script aplica las migraciones (esquema, reglas, plantillas FT-SST-001, bucket
`evidencias`, flota de H&N, actividades y tarifas), publica las Edge Functions,
cierra el registro público, crea la administradora y, con `--codificacion`, crea a
los operadores, deja cada máquina en la obra de su columna UBICACIÓN y asigna a
cada operador su máquina. Se puede repetir sin duplicar nada.

Deja en `supabase/scripts/salida/<ref>/` (fuera de Git):

| Archivo | Qué es | Qué hacer |
|---|---|---|
| `dart_defines.prod.json` | URL y clave pública para la app | Copiar sobre `apps/campo/dart_defines.prod.json` en un PR; al fusionar, el CI saca el APK de prod |
| `panel.env` | Lo mismo para el panel | Ponerlo en Vercel, entorno Production |
| `admin.txt` | Clave inicial de la administradora | Entregarla y borrar el archivo |
| `credenciales_*.csv` | Claves iniciales de los operadores | Entregarlas en persona y borrar el archivo |
| `inconsistencias.md` | Datos de la codificación que no cuadran | Revisarlos con H&N |

La clave secreta del proyecto nunca se escribe en disco: el script la lee de la
CLI y la usa solo mientras corre.

## 3. Después

- Revisar en el panel **Obras y tarifas**: ingeniero de cada obra y valor hora.
- Crear el usuario del encargado de combustible y asignarlo a su obra (el
  importador no lo crea: la codificación no lo trae).
- Respaldo nocturno al NAS: `pg_dump` de la base y copia del bucket `evidencias`.
- Si el proyecto viejo de prod (`ejtwjbsqfbzvkoavuiba`) deja de usarse, avisar
  antes de borrarlo: los celulares con el APK viejo apuntan ahí.
