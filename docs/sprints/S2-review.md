# Sprint 2 · Review y cierre

**Objetivo:** el reporte hecho sin señal llega solo cuando vuelve la red, aunque la app esté cerrada, y la administradora lo consulta y exporta desde un panel web.
**Resultado:** las 4 historias (21 puntos) y el alcance que agregó la PO el 3-nov (avisos de envíos fallidos) están en `main`. El cierre se retomó el 5-dic-2026, después de una pausa desde el 13-nov. Las pruebas de HU-18 en el celular pasaron (rechazo hasta el 5.º intento el 6-dic, sesión vencida con la app cerrada el 12-dic, con el arreglo del PR #27). **Sprint cerrado el 12-dic-2026 por la PO.** La prueba en gama baja a pleno sol se aplaza (el celular de pruebas, Redmi Note 14, es gama media) y queda anotada como pendiente. Sigue abierta la puesta a punto de prod para el piloto. El piloto R0.1, previsto para el 13-nov, **no ha arrancado**.

Documento de traspaso al Sprint 3. Leer junto con `S1-review.md` (sección 6, pendientes que siguen vigentes).

---

## 1. Qué se entregó

| Ítem | Pts | Estado | PR | Qué quedó |
|---|---|---|---|---|
| T-03 CI | 3 | Hecho, con excepción | #12 | `ci.yml` único con filtro de cambios y job `ci-ok`; chequeo de tipos generados (CLI 2.120.0); job `panel`. **Sin protección de rama**: el plan gratuito de GitHub no la permite en repos privados (403). Regla acordada: no fusionar con `ci-ok` en rojo |
| HU-18 Cola en segundo plano | 8 | Hecho y probado en celular | #13, #18, #19, #26, #27 (#20 cerrado, lo reemplaza #27) | WorkManager (tarea única al guardar + periódica de 15 min); tope de 5 rechazos del servidor → `fallido` con "Reintentar"; red y sesión no gastan intento |
| HU-17 Instalar y abrir sin internet | 5 | Hecho | #14, #15, #16 | Sabores `dev` (`co.hyn.campo.dev`) y `prod` (`co.hyn.campo`) con firma real; APK de prod solo en `main`; guía `docs/instalar-app.md` (siempre `arm64-v8a`) |
| HU-21 Panel: consultar y exportar | 5 | Hecho | #17, #18 | `apps/panel/` (React 19, Vite, TS, Tailwind 4, TanStack Query); login por usuario solo para `admin`; filtros en la URL; Excel en el navegador; `crear_admin.ts` |
| (agregado por la PO) Avisos de envíos fallidos | — | Hecho en código | #19 | Tabla `envios_fallidos` + vista `envios_sin_resolver`; aviso en el panel; notificación de Android al 5.º rechazo |
| (extra) Sin respaldo de Android | — | Hecho | #16 | `allowBackup="false"`: la sesión y la cola no viajan a otro celular |

Pruebas en `main`: **61** comprobaciones SQL, **16** Vitest del panel, unas **88** pruebas Flutter, **10** del importador. Una migración nueva: `20261110210934_envios_fallidos.sql` (documentada en `docs/modelo-datos.md`).

## 2. Cómo funciona lo nuevo

**Envío con la app cerrada.** Al guardar un reporte se agenda una tarea única de WorkManager que corre apenas hay red; una tarea periódica de 15 min (el mínimo de Android) es la red de seguridad. La tarea levanta su propio cliente de Supabase, renueva la sesión si venció y usa la misma base SQLite (con `busy_timeout`, porque son dos motores de Flutter). Un reporte "apartado" por una pasada no lo toma otra durante 2 min.

**Clasificación de errores** (`clasificar_error.dart`): red, 408/429/5xx y sesión **no** cuentan intento y detienen la pasada; un rechazo del servidor (permiso, dato inválido) sí cuenta. Tras un rechazo se espera 2 min. Al 5.º, el reporte queda `fallido`: no se reintenta solo, muestra "Reintentar" (también para reportes de días anteriores) y cerrar sesión no lo borra.

**Avisos de envíos fallidos.** Un reporte rechazado no existe en la base, así que el celular manda un aviso aparte a `envios_fallidos` (una fila por `client_id`, con copia de lo llenado). El panel muestra los de `envios_sin_resolver`, que desaparecen solos cuando el reporte llega.

**Sesión del operador.** No vence sola: el token de renovación no expira y *time-box* e *inactividad* están apagados. Solo pide clave al Salir, desinstalar, borrar datos, cambiar de celular o si se revoca. Si se pasa a Supabase Pro, **no** activar esos límites.

## 3. Pruebas en celular real (Redmi Note 14, HyperOS 1.0.7 / Android 14)

| Prueba | Estado |
|---|---|
| Modo avión → cerrar app → quitar modo avión: llega sin abrir la app, una fila | ✅ |
| Igual con ahorro de batería del fabricante | ✅ sin ajustes |
| Forzar detención: no sale hasta abrir la app; al abrirla, sale | ✅ |
| Tarea de fondo con la app abierta: sin "database is locked" | ✅ |
| Rechazo del servidor hasta el 5.º intento, notificación, aviso en el panel, "Reintentar", Salir no lo borra | ✅ 6-dic, con `doyler` (rol cambiado a volquetero en dev y devuelto): notificación, "Detenido" en el panel, Reintentar llega una sola fila. Originó #26 (reintento a los 10 y 30 s al volver la red) |
| Sesión vencida con la app cerrada | ✅ 12-dic con el APK 0.4.2+12 (PR #27, `renovarSesionSiVencio` antes de enviar): más de 1 h en modo avión, llega sin abrir la app |
| Gama baja y a pleno sol (DoD) | ⏸ Aplazada por la PO el 12-dic: no hay celular de gama baja (el Redmi Note 14 es gama media) |

Notas de las pruebas:
- **APK de 32 bits:** en el Redmi el `armeabi-v7a` funciona, pero Android avisa "no es compatible". Se reparte siempre el `arm64-v8a`.
- **Login en prod:** "usuario o clave incorrectos" era usar una clave de dev; cada entorno tiene claves distintas (`salida/` y `salida/prod/`).
- **Dev y prod conviven** en el mismo celular; instalar el APK encima conserva la sesión.

## 4. Decisiones tomadas

| Tema | Decisión |
|---|---|
| Protección de rama | No disponible en el plan; regla manual: no fusionar con `ci-ok` en rojo |
| Error permanente | `fallido` tras 5 rechazos del servidor; espera de 2 min entre rechazos |
| Distribución | APK firmado con sabores; Play Store interna queda para después |
| Excel | En el navegador con `exceljs` perezoso, hasta 10 000 filas |
| Firma de la administradora | Pasa a S3 (depende de adjuntos y `subir-adjunto`) |
| Avisos de envíos fallidos | Entraron a S2 por decisión de la PO (3-nov) |

## 5. Definition of Done: estado real

| Criterio | Estado |
|---|---|
| Código en `main` por PR | Sí (#11 a #19, #26, #27) |
| `tsc` y `flutter analyze` sin errores, CI verde | Sí |
| Pruebas unitarias y RLS por rol | Sí |
| Migración versionada y aplicada en dev | **Sí en dev** (5-dic, 11 migraciones). Prod sin aplicar (requiere autorización de la PO) |
| Gama baja, pleno sol y modo avión | **Parcial.** Modo avión sí; gama baja y sol aplazadas (excepción aceptada por la PO) |
| Desplegada y mostrada a la PO | **Parcial.** APK dev y prod en el CI; panel en Vercel (verificar Root Directory y que se quitó el *Ignored Build Step*). La PO probó todo en dev entre el 5 y el 12-dic; sin demo formal |
| Sin secretos en front ni Git | Sí |
| Changelog y contexto | Este documento; no hay CHANGELOG |

## 6. Pendientes

### Requieren acción de Amilcar
1. ~~Aplicar `envios_fallidos` en dev y repetir la prueba de rechazo.~~ Hecho el 5 y 6-dic.
2. ~~Probar la sesión vencida.~~ Pasó el 12-dic con el PR #27; el PR #20 se cerró.
2b. **Prueba de gama baja a pleno sol** (DoD): aplazada el 12-dic hasta conseguir un celular de gama baja. Repetirla también con el preoperacional de 60 ítems (VC).
3. **Prod para el piloto:** `db push --dry-run` y `db push` de la migración, crear la administradora con `crear_admin.ts`, instalar el APK de prod y entregar las claves de `salida/prod/`.
4. **Vercel:** confirmar Root Directory = `apps/panel`, variables `VITE_*` por entorno y que no queda el *Ignored Build Step*.
5. **Del S1, sin confirmar:** revocar los tokens de Supabase que pasaron por el chat; dónde viven los Excel de H&N.
6. **Microsoft 365:** pedir a Nando el acceso de administrador para HU-27 (DoR de S3). Si no llega, HU-27 arranca sobre Supabase Storage.
7. **Plan de Supabase:** en el plan gratis los proyectos se pausan tras 7 días de poca actividad. Prod sin uso puede estar pausado; pasar a Pro al arrancar el piloto.

### Del producto y la deuda
1. Calendario: con la pausa de ~3 semanas, el plan va un sprint y medio atrás; la 1.0 del 22-ene-2027 hay que reajustarla o recortar (HU-30 es el primer recorte).
2. Un error local de SQLite durante el envío cuenta como rechazo del servidor (raro con `busy_timeout`).
3. Sin pruebas de widgets ni de integración de la interfaz; la tarea con la app cerrada solo se prueba a mano.
4. `npm audit` del panel: 7 avisos moderados en dependencias (`glob`, `uuid`).
5. Ramas `s1/*` y `s2/*` ya fusionadas siguen en GitHub.
6. Respaldos: el cliente compró un NAS (UGREEN DXP4800 Plus, un disco de 8 TB). Propuesta: copia nocturna de la base de prod al NAS y un segundo disco en espejo; el sistema sigue en Supabase y Vercel.
