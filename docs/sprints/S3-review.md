# Sprint 3 · Review y cierre

**Objetivo:** el operador diligencia el preoperacional sin señal, con foto en cada ítem malo; un crítico en M bloquea la máquina en el celular al instante y la administradora recibe la alerta y da el Vo.Bo. en el panel.
**Resultado:** **sprint cerrado el 12-dic-2026.** Las 4 historias (21 puntos) y el arrastre de S2 (firma de la administradora y Firmar en lote) están en `main`, aplicados en dev y probados por la PO en celular y panel: las 9 pruebas pasaron. Las evidencias van a **Supabase Storage**; SharePoint queda para cuando se decida la arquitectura de almacenamiento. Prod quedó al día con S2 y S3 el 12-dic (migraciones y funciones), con autorización de la PO.

Documento de traspaso al Sprint 4. Leer junto con `S2-review.md` (sección 6) y `S3.md`.

---

## 1. Qué se entregó

| Ítem | Pts | Estado | PR | Qué quedó |
|---|---|---|---|---|
| HU-08 Preoperacional | 8 | Hecho | #22, #23, #28 | Formulario por plantilla de la familia del equipo (FT-SST-001 v2), B / M / N/A con "Todo bueno" por sección, concepto calculado en el celular, firma del operador; Vo.Bo. en lote en el panel. `exigir_preoperacional = true` (migración `20261212120000`) |
| HU-09 Bloqueo y alertas | 3 | Hecho | #23 | Bandeja de alertas en tiempo real, plazo de 72 h en RESTR., cierre de novedad con orden de trabajo que libera el equipo |
| HU-19 Fotos y firmas sin señal | 5 | Hecho | #25 | Foto obligatoria en cada M (< 500 KB), cola de adjuntos aparte (drift v5 `adjuntos_pendientes`), borrado solo con confirmación del servidor |
| HU-27 Evidencias | 5 | Hecho sobre Storage | #24, #25 | Bucket `evidencias`, Edge Functions `subir-adjunto` y `adjunto-url`, miniaturas y foto completa en el panel. **SharePoint aplazado** (ver sección 4) |
| (arrastre S2) Firma de la administradora | — | Hecho | #25 | "Mi firma" en el panel; Firmar uno o varios controles diarios |
| (arrastre S2) HU-18 en celular | — | Hecho | #26, #27 | Reintento a los 10 y 30 s al volver la red; renovar la sesión vencida antes de enviar |

APK al cierre: **0.4.2+12** (dev). Migraciones en dev: **12**, local y remoto coinciden. Prod (12-dic, 6 pm): 12 migraciones aplicadas por la PO con `db push` (verificado en el SQL Editor: `exigir_preoperacional = true`, bucket `evidencias`, tabla `envios_fallidos`); `subir-adjunto` y `adjunto-url` activas (v1).

## 2. Cómo funciona lo nuevo

**Plantilla según el equipo.** Cada tipo de equipo tiene una familia del formato (VC 60 ítems, VL 39, EX 47, ML 49, CP 39). `datos_campo` trae la plantilla del equipo asignado; los ítems de otro tipo de máquina (`aplica_a`, p. ej. "Retroexcavadora: estabilizadores") se ocultan y quedan N/A. Los equipos menores no llevan preoperacional. Las plantillas salen del Excel con `supabase/scripts/generar_datos_referencia.py`; un formato nuevo es una migración con `--version` + 1.

**Exigencia del preoperacional.** Con el parámetro en true, la app solo abre el control diario con el preoperacional del día guardado, y con NO APTO solo admite varado o mantenimiento. El servidor nunca rechaza: un control sin preoperacional queda `a_revisar` con "sin preoperacional del día".

**Fotos.** La app pide la foto a la app de Cámara del sistema (`image_picker`), así que Android no pide permiso de cámara. Si la cámara no abre, se puede seguir "Sin foto" y queda la nota en la observación.

## 3. Pruebas en celular y panel (dev, APK 0.4.2+12, 12-dic)

| # | Prueba | Estado |
|---|---|---|
| 1 | M sin foto no deja enviar; con foto y firma sí; crítico en M → NO APTO con confirmación | ✅ |
| 2 | Modo avión → cerrar app → quitar modo avión: reporte, foto y firma llegan una vez | ✅ |
| 3 | Cámara que no abre → "Seguir sin foto" | ✅ (no hay permiso que negar; cubierta también por `preoperacional_page_test.dart`) |
| 4 | Con NO APTO, el control diario solo acepta varado o mantenimiento | ✅ |
| 5 | Sin preoperacional del día no abre el control diario | ✅ |
| 6 | Vo.Bo. sin firma lleva a "Mi firma"; Vo.Bo. en lote | ✅ |
| 7 | "Ítems en M" muestra foto y firma del operador | ✅ |
| 8 | Alerta sin recargar; cerrar novedad con orden de trabajo libera el equipo | ✅ |
| 9 | Firmar varios controles diarios a la vez | ✅ |
| — | Gama baja a pleno sol (DoD, viene de S2) | ⏸ Aplazada: no hay celular de gama baja |

## 4. Decisiones tomadas

| Tema | Decisión |
|---|---|
| Almacenamiento de evidencias | Supabase Storage (`proveedor = 'supabase'`). SharePoint se decide junto con la arquitectura de almacenamiento (acceso de Nando al Microsoft 365 pendiente). La regla 5 de `CLAUDE.md` sigue siendo el objetivo |
| Firma del operador | Trazo en pantalla guardado como PNG, enviado como adjunto `firma` |
| Fotos en M | Obligatorias; si la cámara falla, "Sin foto" con nota (regla 3) |
| Plantillas | Las del servidor tal como llegan en `datos_campo`; edición desde el panel (HU-10) después |
| Gama baja | Aplazada por la PO; el celular de pruebas es gama media |

## 5. Definition of Done: estado real

| Criterio | Estado |
|---|---|
| Código en `main` por PR | Sí (#22 a #29) |
| CI verde | Sí |
| Pruebas unitarias y RLS por rol | Sí; prueba SQL nueva para `exigir_preoperacional` |
| Migración versionada y aplicada en dev | Sí (12 de 12), también en prod |
| Gama baja, pleno sol y modo avión | **Parcial.** Modo avión sí; gama baja aplazada |
| Desplegada y mostrada a la PO | Sí en dev; la PO hizo las 9 pruebas |
| Sin secretos en front ni Git | Sí |

## 6. Pendientes

### Requieren acción de Amilcar
1. **Lo que falta en prod para el piloto** (cada paso con autorización de la PO):
   - ~~Migraciones de S2 y S3 y funciones de fotos~~: hecho el 12-dic.
   - Crear la administradora en prod con `crear_admin.ts` (la clave sale una vez; guardarla fuera del repo).
   - Revisar que los operadores de prod tengan clave y entregarlas (`salida/prod/`, fuera de Git).
   - Generar e instalar el APK de **prod** (sale del CI solo en `main`, sabor `prod`, `arm64-v8a`).
   - Vercel: panel de prod con Root Directory `apps/panel`, variables `VITE_*` de prod y sin *Ignored Build Step*.
   - Probar en prod un preoperacional con foto y un control diario de punta a punta.
   - Supabase Pro al arrancar el piloto (el plan gratis pausa tras 7 días sin uso y no hace respaldos) y respaldo nocturno al NAS: base (`pg_dump`) y archivos del bucket `evidencias`.
   - Revocar los tokens de Supabase que pasaron por el chat (del S1).
2. ~~**Arquitectura de almacenamiento:** decidir SharePoint frente a Storage.~~ Decidido el 16-dic-2026: Supabase Storage + respaldo al NAS (ADR-03 en `fase1-backlog.md`). Queda armar el respaldo nocturno al NAS (punto 1).
3. **Gama baja a pleno sol** cuando haya un celular de gama baja, incluida la plantilla de 60 ítems.

### Del producto y la deuda
1. Rendimiento del formulario de 60 ítems en gama baja: sin medir.
2. Sin pruebas de integración de la cámara real ni de la subida con la app cerrada; solo a mano.
3. Calendario: S4 (combustible y volquetas) del 12 al 23-ene-2027 según `S3.md`.
