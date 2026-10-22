# Sprint 1 · Review y cierre

**Objetivo:** un operador envía su control diario desde el celular y el servidor le pone obra y equipo solos.
**Resultado:** las 6 historias (21 puntos) están en `main` y funcionando en dev. Faltan la demo formal de la review y varios cabos de entorno, listados en "Pendientes". Prod existe, tiene el esquema y los operadores reales, y **nada lo usa todavía**.

Este documento es el traspaso al Sprint 2 (se hará en otro chat): qué se hizo, cómo funciona, qué quedó a medias y qué hay que tener en cuenta. Para arrancar el chat nuevo, usar el primer mensaje de `docs/sprints/README.md` con `docs/sprints/S2.md`.

---

## 1. Qué se entregó

| Ítem | Pts | Estado | PR | Qué quedó |
|---|---|---|---|---|
| T-01 Supabase versionado | 3 | Hecho | #2, #8, #9 | `supabase/config.toml`; flujo dev/prod en el README; prod reconstruido desde el repo con `db push` sin pasos manuales |
| T-02 Modelo aplicado | 5 | Hecho | #3 | Modelo en dev y en prod; 53 comprobaciones en dev; tipos TypeScript en `apps/panel/src/lib/database.types.ts` |
| T-04 Base Flutter | 3 | Hecho | #4 | App `apps/campo/` con SQLite local, cola de salida y CI que compila el APK |
| HU-01 Login por usuario | 2 | Hecho | #5 | Usuario sin correo, entrada sin red, pantalla por rol, salida sin perder reportes |
| HU-07 Carga inicial | 3 | Hecho | #6 | Importador del maestro; 21 equipos y 19 operadores en dev y en prod |
| HU-11 Control diario | 5 | Hecho | #7 | Formulario, cola con reintento, vista de solo lectura |
| (extra) Script de claves | — | Hecho | #8 | `cambiar_clave.ts`; parche hasta HU-03 |

Pruebas al cierre: **56** comprobaciones SQL (`modelo_test.sql`), **49** pruebas Flutter, **8** pruebas del script. `flutter analyze` sin hallazgos. Sobre `main`: no hubo migraciones nuevas en el sprint (son las 9 de `reinicio`), por eso `docs/modelo-datos.md` no cambió.

## 2. Cómo funciona (para entenderlo, no solo usarlo)

**Dos proyectos Supabase, un solo esquema.** El esquema vive en `supabase/migrations/` y viaja del repo a los proyectos: a dev con `db reset --linked` (borra y recrea) y a prod **solo** con `db push` (aplica lo nuevo, sin seed). Los datos nunca viajan entre proyectos. El CLI apunta a un proyecto a la vez (el "vinculado", `supabase/.temp/project-ref`); se deja siempre en dev.

**Login sin correo.** Auth exige un correo; la persona escribe solo su usuario. La app arma `usuario@hyn.local` por dentro y llama `signInWithPassword`. Ese correo no existe como buzón, por eso "recuperar clave por correo" no sirve y las claves se cambian con el script. El dominio va compilado en la app porque, sin sesión, RLS no deja leerlo de la base.

**Caché y trabajo sin señal.** Al entrar, la app llama una sola vez `rpc('datos_campo')`, que devuelve todo lo que necesita (perfil, asignación, equipo, parámetros...) y lo guarda entero en SQLite. Al abrir sin red usa esa copia. Si hay sesión pero nunca se guardó nada y no hay red, muestra un aviso con reintento.

**La cola de salida y "reenviar no duplica".** Un reporte se guarda primero en SQLite con un `client_id` (UUID generado en el celular) y `capturado_en`, y después se intenta enviar. El envío es un `upsert` con `ignoreDuplicates`, que en el servidor es `on conflict (client_id) do nothing`: mandar el mismo reporte dos veces deja una sola fila. Un envío que falla (sin señal) queda en estado `error` **y se reintenta** (corregido en este sprint; antes no).

**El servidor manda.** El celular envía persona, obra, equipo y fecha solo como respaldo. El trigger `t10_contexto` los vuelve a fijar desde la asignación vigente. La lectura inicial no la manda el celular: la calcula el servidor (`lectura_anterior`) como el último final del equipo. Si algo no cuadra (final menor que el anterior, más de 24 h en horas, segundo reporte del día), el reporte **no se rechaza**: se guarda con `estado = 'a_revisar'` y un motivo. Un reporte hecho sin señal que se rechaza es un dato perdido.

**Control diario.** El operador ve obra, equipo y fecha bloqueados y digita solo el horómetro final. La app valida antes de enviar (final ≥ anterior; ≤ 24 h solo en equipos en horas, en km no hay tope). Enviado el del día, la app muestra ese reporte en solo lectura, tomado de la cola local o, tras reinstalar, del servidor.

**Importador.** `supabase/scripts/importar_maestro.ts` lee la pestaña `EQUIPOS` de `Formato_Preoperacional.xlsx` y crea obra, equipos, usuarios de Auth, perfiles y asignaciones. Se puede repetir sin duplicar y no cambia claves existentes. Deja un `inconsistencias.md` para H&N y un `credenciales_<fecha>.csv` con las claves iniciales (fuera de Git).

## 3. Decisiones tomadas

| Tema | Decisión |
|---|---|
| Serie duplicada MN-04 / RC-03 | Se cargan los dos equipos **sin serie** y se reporta (el índice único la rechazaría) |
| Roles al importar | VOLQUETA → `volquetero`; el resto, incluidos VH-01..03 en km → `operador` |
| Apellidos faltantes (Fredy, Doyler, Wilson) | Se dejan así: ellos trabajan con ese usuario |
| Serie de MN-04 / RC-03 | No se verifica en placa por ahora |
| Piso de Android | **7.0 (API 24)**: es el piso del motor de Flutter 3.47.7; H&N confirmó que nadie usa Android 6 |
| Obra piloto | "Obra Prueba" (en dev y en prod) |
| Reporte de hoy | La app consulta `reportes_diarios` directamente (RLS lo permite); sin migración |
| Diseño visual | Primero que funcione; el diseño queda para después |

## 4. Problemas encontrados y cómo se resolvieron

- **La cola no reintentaba los envíos fallidos.** `pendientes()` solo traía `pendiente`; un envío hecho sin señal pasaba a `error` y no volvía a intentarse. Ahora incluye `error`. (PR #7)
- **Cerrar sesión no volvía al login.** Tras `pushReplacement` no había ruta a la que hacer `pop`. Ahora vuelve a la puerta de inicio. Y el registro de prueba de T-04 (sin tabla destino) habría bloqueado la salida para siempre: solo cuentan los reportes de tipos con enviador. (PR #5)
- **`[auth.email] enable_signup = false` apagaba el login con clave en el Supabase local** (422 `email_provider_disabled`), no solo los registros. Se dejó en `true`; los registros públicos se bloquean con `[auth] enable_signup = false`. El proyecto dev remoto nunca estuvo afectado. (PR #8)
- **`minSdk`.** El plan decía 23; `flutter build` revierte cualquier valor menor que el del motor (24). Se dejó `flutter.minSdkVersion` y se documentó.
- **Token de Supabase limitado a un proyecto.** Un token creado antes que prod no ve prod (403, y la lista de organizaciones sale vacía). Hay que generar el token con alcance a la organización.
- **`modelo_test.sql` no corre contra dev con datos reales.** Asume una base recién reseteada (una obra, sin asignaciones); con las dos obras de dev choca al asignar. El CI lo corre sobre una base limpia en cada PR. Documentado en la cabecera de la prueba.
- **El NDK/CMake de Android se descargan en el primer build** (varios GB, y una descarga se atascó una vez). Es costo de la primera vez; el CI lo cachea.

## 5. Definition of Done: estado real

| Criterio | Estado |
|---|---|
| Código en `main` por PR | Sí (PR #1 a #9) |
| `flutter analyze` sin errores; CI verde | Sí, salvo el check de Vercel (ver pendientes) |
| Pruebas unitarias y de RLS por rol | Sí: 56 SQL, 49 Flutter, 8 del script |
| Migración versionada y aplicada en dev | Sí, y también en prod (sin migraciones nuevas en S1) |
| Probada en Android gama baja, a pleno sol y en modo avión | **Parcial.** Probada por la PO en un celular real y en modo avión. **No probada a pleno sol** ni en un equipo de gama baja confirmado |
| Desplegada (APK) y mostrada a la PO | **Parcial.** APK instalado por cable desde el computador. El APK que genera el CI aún no se ha instalado ni verificado |
| Sin secretos en el front ni en Git | Sí. Los tokens del CLI pasaron por el chat (ver pendientes) |
| Changelog y documento de contexto actualizados | Este documento y `S2.md`. No existe un `CHANGELOG` |

## 6. Pendientes y cosas a tener en cuenta

### Requieren acción de Amilcar

1. **Revocar los tokens de Supabase** que pasaron por el chat (`sbp_fc12…`, `sbp_fcb3…`, `sbp_fcd4…`), en Account → Access Tokens. Cualquiera de ellos tiene alcance sobre la cuenta. Generar uno nuevo cuando haga falta.
2. **Entregar las credenciales.** Las claves iniciales de dev y de prod están en `supabase/scripts/salida/` y `salida/prod/` (fuera de Git, permisos 0600). Las de prod **no se han entregado**. Se cambian con `cambiar_clave.ts`.
3. **Pasar los horómetros actuales de los equipos a H&N** para cargar `lectura_base`; ver el punto 2 de la sección siguiente.
4. **Decidir dónde viven los Excel.** `Formato_Preoperacional.xlsx` y el de codificación están **sin versionar** en la raíz (contienen nombres reales de operadores). El README del importador los referencia, así que otra persona no podría correrlo. No se subieron a Git a propósito.
5. **Vercel.** Cada PR muestra el check de Vercel en rojo ("Deployment was blocked") aunque se pausaron los deploys; hay que desconectar el repo o configurar "Ignored Build Step". No es nuestro CI.

### Del producto

1. **La demo de la review no se ha hecho formalmente.** La PO probó HU-11 y reportó que funciona; falta mostrar el flujo completo ante la review.
2. **La "lectura inicial calculada" aún no se ha demostrado.** El primer reporte de cada equipo sale con `lectura_inicial` vacía porque la hoja no trae el horómetro actual y no hay un reporte anterior. Para mostrarla hace falta cargar `lectura_base` (propuesta: columna opcional `horometro_actual` en el importador) o un segundo reporte en otro día.
3. **No existe un APK de prod, ni se ha instalado nada contra prod.** Todos los APK (el de cable y el del CI) apuntan a dev. Para uno de prod: `--dart-define-from-file=dart_defines.prod.json` y, en el CI, secretos `_PROD` y un job aparte.
4. **Dev y prod comparten el nombre de paquete** (`co.hyn.campo`). Instalar uno sobre otro reemplaza la app y deja la sesión/caché del otro entorno. Conviene un sufijo para dev (`applicationIdSuffix ".dev"`) antes de repartir APK.
5. **El reintento de envío solo ocurre con la app abierta** (al abrir y al volver la red). Con la app cerrada no sale nada hasta abrirla. Eso es HU-18 (WorkManager, S2). Además no hay tope de reintentos: un error permanente reintenta para siempre.
6. **Datos de H&N por resolver**, ya reportados en `inconsistencias.md`: serie de MN-04/RC-03 (sin serie), placas de VOL-02/VOL-03, motor de MN-01, código MN-02 duplicado con la hoja GPS (CM-01 = VH-01, CMT-02 = VH-02), apellidos de Fredy/Doyler/Wilson, y RC-01 y CP-01 sin operador.
7. **Reglas que HU-11 deja apagadas a propósito:** el control diario no exige preoperacional (`parametros.exigir_preoperacional = false`, se activa en S3); sin fotos (HU-19, S3); sin pantalla de firma de la administradora (HU-21, S2). "Otro" sin texto solo lo valida la app, no el servidor.
8. **No existe un usuario administrador** en dev ni en prod: el importador solo crea operadores y volqueteros. El panel del Sprint 2 lo necesita.
9. **Claves.** `debe_cambiar_clave` queda en `true` pero la app lo ignora hasta HU-03 (S6). No hay pantalla de cambio de clave.
10. **Pruebas que faltan:** no hay pruebas de widgets ni de integración de la interfaz (se probó a mano), y el arranque sin red de la puerta de inicio (`AppRouterGate`) no tiene una prueba con Supabase simulado; sí están probadas sus piezas (`decidirDestino`, la caché, la cola).
11. **Deuda menor:** `exceljs` trae paquetes deprecados (solo afecta al script local); `workmanager_android` avisa del plugin de Kotlin (se usará en S2); quedan ramas `s1/*` sin borrar en GitHub; el Supabase local sigue levantado en Docker (`supabase stop` para liberarlo).

## 7. Entornos y llaves

| | dev | prod |
|---|---|---|
| Ref | `kxlwjhpuyesohliwuqwk` | `ejtwjbsqfbzvkoavuiba` |
| Región | us-east-1 | us-east-2 |
| Contenido | Esquema + seed + 19 operadores de prueba | Esquema (sin seed) + 21 equipos + 19 operadores reales, "Obra Prueba" |
| Uso hoy | Todo el desarrollo y las pruebas | **Ninguno** |

Dónde está cada cosa:
- **`.env.example`** (en Git): refs, URLs y claves **publicables** de dev y prod. Las claves publicables no son secretas (van dentro de cada APK y las protege RLS).
- **`.env.local`** (local, ignorado por Git, 0600): la service role key de **dev**. La de **prod no se guarda en ningún archivo**: se obtiene con el token cuando hace falta (instrucciones en `.env.example`).
- **`apps/campo/dart_defines.dev.json` y `dart_defines.prod.json`** (en Git, solo valores públicos): `flutter run --release --dart-define-from-file=dart_defines.dev.json`.
- **GitHub (secretos del repo):** `SUPABASE_URL_DEV` y `SUPABASE_PUBLISHABLE_KEY_DEV`, que usa el CI para compilar `campo-apk-dev`. No hay `_PROD`.
- **Nunca** en Git ni en `apps/`: la service role key y el token del CLI.

## 8. Comandos que se usarán a diario

```bash
# Base de datos (siempre con dev vinculado: cat supabase/.temp/project-ref)
supabase start && supabase db reset                    # local
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/modelo_test.sql
supabase db push --dry-run                             # antes de cualquier push

# App
cd apps/campo && flutter analyze && flutter test
flutter run --release --dart-define-from-file=dart_defines.dev.json

# Scripts (variables desde .env.local)
set -a; source .env.local; set +a
cd supabase/scripts && npm test
SUPABASE_URL=$DEV_SUPABASE_URL SUPABASE_SERVICE_ROLE_KEY=$DEV_SUPABASE_SERVICE_ROLE_KEY \
  node --experimental-strip-types cambiar_clave.ts --usuario fredy --dry-run
```
