# Modelo de datos — base (T-02)

Fuente de verdad: `supabase/migrations/`. Este documento explica el porqué; si algo no coincide, manda la migración.

## Diagrama

```mermaid
erDiagram
  perfiles ||--o{ asignaciones : "tiene"
  obras ||--o{ asignaciones : ""
  equipos ||--o{ asignaciones : ""
  equipos ||--o{ ubicaciones_equipo : "está en"
  obras ||--o{ ubicaciones_equipo : ""
  tipos_equipo ||--o{ equipos : "clasifica"
  perfiles ||--o{ firmas : "guarda"

  plantillas_inspeccion ||--o{ plantilla_items : ""
  plantillas_inspeccion ||--o{ preoperacionales : "versión usada"
  equipos ||--o{ preoperacionales : ""
  perfiles ||--o{ preoperacionales : "operador / Vo.Bo."
  preoperacionales ||--o{ preoperacional_items : ""
  plantilla_items ||--o{ preoperacional_items : ""

  preoperacionales ||--o{ novedades : "abre (ítem en M)"
  equipos ||--o{ novedades : ""
  novedades ||--o{ alertas : ""
  preoperacionales ||--o{ alertas : ""

  equipos ||--o{ reportes_diarios : ""
  preoperacionales ||--o{ reportes_diarios : "del día"
  firmas ||--o{ reportes_diarios : "firma usada (historial)"
  perfiles ||--o{ firmas_obra : "pidió la firma"
  equipos ||--o{ tanqueos : ""
  tanqueos ||--o{ solicitudes_combustible : "atiende"
  equipos ||--o{ viajes_material : ""
  materiales ||--o{ viajes_material : ""

  adjuntos }o--|| preoperacionales : "client_id"
  perfiles ||--o{ envios_fallidos : "avisa"
  envios_fallidos |o..o| reportes_diarios : "client_id (al llegar, se resuelve)"
  resumenes ||..|| preferencias_tablero : "tablero"
```

`adjuntos` se enlaza por `(entidad, entidad_client_id)`: sirve a cualquier reporte, a cada ítem del preoperacional y a la firma guardada, y la foto puede llegar antes o después que su reporte.

Los archivos van al bucket privado `evidencias` de Supabase Storage (migración `20261205120000_bucket_evidencias`, tope 3 MB, JPEG/PNG/WebP), con respaldo nocturno al NAS de la oficina (ADR-03, decidido el 16-dic-2026). Nadie lo toca directo: solo las dos Edge Functions con la service role. `drive_id`, `item_id` y `web_url` quedan sin uso.

## Tablas

| Grupo | Tabla | Para qué |
|---|---|---|
| Catálogo | `perfiles` | Una fila por usuario de Auth: rol, cédula, licencia (va en el encabezado del preoperacional) |
| | `obras` | Obras activas o cerradas. `responsable`: ingeniero o residente que pide MTO-PRC-003 en el control diario; `contratista`: para quién se trabaja (dic-2026) |
| | `tipos_equipo` | 14 tipos: familia del formato (elige la plantilla), unidad (h / km / ninguna), prefijo de código. Los menores (RAN, CAN, TRO) no tienen familia |
| | `equipos` | Código (dos dígitos: EXC-01, como la codificación de H&N), datos de placa (en maquinaria, el No. de registro MC…), `estado_manual` (lo pone la administradora) y `estado` (calculado) |
| | `ubicaciones_equipo` | En qué obra está cada máquina, con vigencia (una a la vez). La obra es la de la máquina. Sin ubicación vigente = **sin obra fija** (camionetas y vehículos que andan por varias obras, 18-dic-2026): sus reportes se guardan sin obra, no quedan a revisar, el tanqueo toma la obra del encargado y sus pedidos de combustible los ve cualquier encargado |
| | `asignaciones` | Operador o conductor → máquina (la obra la toma de la máquina, trigger `t05_obra_del_equipo`; vacía si la máquina no tiene obra fija); encargado de combustible → obra, sin máquina. Los vehículos (familias VC y VL: volqueta, camión, camioneta, motocarro) los maneja un conductor (rol `volquetero`, en pantalla "Conductor"), que no hace control diario; las máquinas de trabajo, un operador. Sin traslapes por persona ni por equipo (restricción de exclusión) |
| | `materiales` | Lista del viaje de volqueta: la del control de viajes de H&N (MTO-FTO-009: residuo de excavación, crudo, sub base, afirmado…). Las de la lista del proveedor quedan inactivas (dic-2026) |
| | `actividades` | Lista corta de actividades del control diario (excavación, cargue de volqueta, compactación…), sacada del control de horas de H&N. Solo la administradora la cambia |
| | `canteras` | Canteras de H&N (MTO-FTO-009) que el conductor toca en vez de escribir; `viajes_material.cantera` sigue siendo texto |
| | `tarifas_equipo` | Valor hora máquina (lista de maquinaria de H&N). Tabla aparte porque `equipos` la lee cualquier usuario: solo la administradora la ve |
| | `tarifas_viaje` | HU-36 (S7). Valor por viaje de cada recorrido (origen y destino, en mayúsculas). Se recuerda el último que se cobró. Solo la administradora la ve |
| | `campos_formulario` | HU-33 (S7). Ítems que la administradora agrega al control diario, al tanqueo o al viaje: nombre, tipo (`si_no`, `lista`, `numero`, `texto`), opciones, obligatorio, quién lo llena (`celular` o `panel`), tipos de máquina y máquinas concretas (`equipos`; sale si el tipo o la máquina está; las dos vacías = todas), orden y `activo`. Quitar = desactivar. Las respuestas van en `datos_extra` (jsonb `{id del ítem: valor}`) de `reportes_diarios`, `tanqueos` y `viajes_material`. Sin un ítem obligatorio el reporte se guarda igual y no queda a revisar: el panel lo muestra "sin responder" |
| | `firmas` | Firma guardada de la administradora. Sin uso desde el 24-dic-2026: el Vo.Bo. ya no la pide; una vigente, las anteriores se conservan |
| | `firmas_obra` | HU-37. Una fila cada vez que el representante de la obra firma después uno o varios controles diarios: quién, cuándo y los `client_id` que firmó |
| | `parametros` | Reglas que pueden cambiar sin código: plazo RESTR. (72 h), máximo de horas por día (24), exigir preoperacional, zona horaria, jornada para la utilización (`horas_jornada`, 8) |
| Preoperacional | `plantillas_inspeccion`, `plantilla_items` | FT-SST-001 v2: 5 plantillas, 234 ítems, 92 críticos. `aplica_a` oculta los ítems de otro tipo de máquina. Una plantilla usada no se edita: se versiona |
| | `preoperacionales`, `preoperacional_items` | Uno por equipo y día. Concepto calculado en el servidor. Vo.Bo. solo del RESTR. (24-dic-2026), sin firma: quién (`vobo_por`), cuándo (`vobo_en`) y, si fue por teléfono, a qué hora (`autorizado_en`). `liberado_en`/`liberado_por`: NO APTO liberado por la administradora (se marca al cerrar la última novedad crítica) |
| | `novedades` | `origen` dice de dónde viene. `preoperacional`: cada ítem en M, una abierta por equipo e ítem (se reutiliza cada día), se cierra con orden de trabajo. `campo` (HU-41): la reporta la persona desde la app con `client_id`, `tipo` (`dano`, `inconveniente`), texto y fotos (adjuntos con entidad `novedad`); no cambia el estado del equipo hasta que la administradora lo bloquea (`critico`, `bloqueada_por`, `bloqueada_en`). `cierre`: `corregida` (con orden de trabajo), `resuelta` o `descartada` (con `nota_cierre`). Nunca se borran |
| | `alertas` | Bandeja del panel (Realtime): `no_apto`, `restringido`, `novedad_vencida`, `novedad_campo` |
| Campo | `reportes_diarios` | Control diario: solo lectura final; la inicial la pone el servidor. Actividad (`actividad_id` o `actividad_otra`) y novedades `lluvia`, `sin_acceso`, `sin_frente` según MTO-PRC-003 (dic-2026). Sin actividad llega igual. `recibo`: número del recibo de horas en papel, opcional (HU-34); repetido en la misma máquina llega a revisar. El standby es solo Sí o No (`hubo_standby`); `horas_standby` (HU-38) quedó sin uso por decisión del 22-dic-2026 |
| | `tanqueos`, `solicitudes_combustible` | Un tanqueo cierra las solicitudes pendientes del equipo. Galones con tres decimales (H&N despacha por pesos), precio del galón (obligatorio desde el S5: sin precio o en cero llega a revisar), `ciudad` donde se tanqueó o de donde viene el combustible (obligatoria desde el S8: sin ella llega a revisar; máximo 60 letras, lo que sobra se recorta) y número de recibo en papel (dic-2026). `pagado_hyn` (HU-32, S7): lo pagó H&N, lo cobran después o vacío = sin marcar; sin marcar no queda a revisar. Desde el 22-dic lo marca solo la administradora: la app ya no lo pregunta (la columna sigue aceptando lo que manden apps anteriores). `equipo_id` vacío = **Bodega** (HU-34, S7) de la obra que escoge el encargado en el celular (S8; si no la manda o está cerrada, queda la suya): sin lectura y sin contar en el consumo de ninguna máquina. Llegan a revisar una lectura menor que la del tanqueo anterior y un recibo repetido en la obra |
| | `permisos_tanqueo` | HU-31: persona × máquina (`equipo_id`) con vigencia (`desde`, `hasta`, sin traslape por persona y máquina). La administradora autoriza a un operador, conductor o encargado a tanquear una o varias máquinas, estén en la obra que estén. Desde el 21-dic-2026 el permiso es por máquina: las filas con `obra_id` son permisos por obra cerrados ese día (historial; un CHECK `not valid` impide crear más). RLS: la persona ve los suyos; solo la administradora escribe |
| | `viajes_material` | Un registro por viaje (ADR-04). `recibo`: número de la remisión en papel (dic-2026) |
| | `adjuntos` | Ruta del archivo en Storage (`ruta_storage`); nunca URLs de descarga |
| | `envios_fallidos` | Aviso que manda el celular cuando el servidor **rechaza** un reporte (que entonces no existe en su tabla): tipo, error, intento N de 5, `detenido` y copia de lo que se llenó (`datos`). Una fila por `client_id` del reporte; cada rechazo la actualiza. Persona, equipo y obra los fija el servidor. La vista `envios_sin_resolver` muestra solo los que aún no llegaron a su tabla (se resuelven solos). S2, 3-nov-2026 |
| Panel | `resumenes`, `preferencias_tablero` | Catálogo configurable del tablero y corte semanal de la administradora |
| | `auditoria` | Valor anterior, nuevo, quién y motivo de cada corrección |
| | `cuentas_cobro` | HU-36 (S7). Cuenta de cobro cerrada: número consecutivo, a quién, periodo, `renglones` congelados (cantidad, valor unitario, valor y el detalle de cada reporte), `combustible` (todo el del periodo, solo informativo) y total. Los tanqueos marcados van como renglón. No se edita: se anula con motivo y el número no se reusa. `cuenta_id` en `reportes_diarios`, `viajes_material` y `tanqueos` dice en qué cuenta va cada reporte (vacío = sin cobrar) |

## Reglas que viven en la base

1. **Reenviar no duplica.** Cada reporte trae `client_id` (UUID del celular), que es único. Inserte con `on conflict (client_id) do nothing`.
2. **El servidor fija el contexto.** Persona (`auth.uid()`), obra, equipo y fecha (en hora de Colombia) salen de la asignación vigente en `capturado_en` (trigger `t10_contexto`). Si no hay asignación, se guarda lo que mandó el celular y el reporte queda a revisar. La obra es la de la máquina (`ubicaciones_equipo`), también en los viajes de volqueta; en `tanqueos` es la de la máquina tanqueada (la del encargado si la máquina no está ubicada).
3. **Nunca se rechaza un reporte de campo por una regla de negocio.** Queda `estado = 'a_revisar'` con `motivo_revision`. Los CHECK solo cubren lo que un cliente correcto nunca manda (galones > 0, m3 ≥ 0).
4. **Concepto del preoperacional:** NO APTO si hay un crítico en M; RESTR. si hay otro M; si no, APTO. El celular lo calcula para bloquear sin señal y el servidor lo recalcula. Un preoperacional incompleto queda a revisar.
5. **Estado del equipo** = el de mayor prioridad entre `estado_manual` y las novedades abiertas: fuera de servicio > no apto > mantenimiento > varado > restringido > operativo. Una novedad de campo solo cuenta cuando la administradora la usó para bloquear.
6. **Lectura inicial** del control diario = último final del equipo antes de esa fecha (o `lectura_base`). Final menor que el anterior, o más de 24 h, queda a revisar.
7. **Duplicados del día** (dos preoperacionales del mismo equipo, dos controles del mismo operador): el segundo queda a revisar. Índice único parcial sobre los `enviado`.
8. **Correcciones** solo por `corregir_reporte(tabla, id, cambios, motivo)`: lista blanca de columnas, motivo obligatorio y registro en `auditoria`.
9. **Quién tanquea (HU-31).** Guarda tanqueos el encargado de combustible o quien tenga o haya tenido un permiso (`puede_guardar_tanqueos()`). Puede tanquear, en un instante, las máquinas de la obra de su asignación si es encargado (`obras_de_tanqueo`) y las máquinas de sus permisos vigentes (`equipos_de_tanqueo`). Queda a revisar el tanqueo de cualquier otra máquina (también si el permiso venció antes de la captura), el que despacha y recibe la misma persona y el que llega sin precio del galón (S5).
10. **Obra cerrada (S5).** No recibe ubicaciones de máquinas, asignaciones ni permisos de tanqueo (trigger `tz_obra_activa`). Los cambios a `obras` quedan en `auditoria`.
11. **Reporte cobrado (HU-36).** Un control diario, un viaje o un tanqueo que va en una cuenta de cobro no cambia de máquina, obra, fecha, lecturas, m³, recorrido, galones, precio ni valor, ni se anula, sin anular antes la cuenta (trigger `t80_cobrado`). Un reporte puede ir en varias cuentas (Amilcar, 23-dic-2026): `cuenta_id` es la última sin anular y `cuentas_cobro.reportes` dice cuáles lleva cada una. Recibo, observaciones, firma y "a revisar" sí cambian. El celular no puede marcar un reporte como cobrado.
12. **Firmas del control diario (HU-37).** Firman el operario y el representante de la obra, en el celular. Las imágenes son adjuntos del reporte con categoría `firma`: orden 1 el operario, orden 2 el representante. `representante_nombre`, `representante_cedula` y `representante_firmado_en` van en el reporte; sin esa fecha, está sin firma. Si firmó después, la firma se guarda aunque el control no haya llegado: el trigger `t26_firma_obra` se la pone al entrar. Nada de esto rechaza un reporte. `firmado_por`, `firmado_en` y `firma_id` (la administradora) quedan como historial y ya no cuentan. También se puede firmar en la pantalla del panel (`firmar_en_panel`): firma la persona misma, nunca la administradora por ella; `operario_firmado_en`, `firma_operario_panel_por` y `firma_obra_panel_por` dicen cuándo y con qué usuario abierto, y desde el celular siempre llegan vacías.
13. **Número propio (HU-38).** Cada control diario, viaje y tanqueo recibe un `numero` consecutivo por tipo al llegar (trigger `t85_numero`). Nadie lo elige ni lo cambia, y reenviar no gasta otro. El panel lo muestra como `H-0012`, `V-0012` o `T-0012`; si el reporte trae `recibo` en papel, se muestra ese. Puede haber saltos si un envío falla a mitad de camino. El conductor y el encargado también firman lo que reportan: adjunto `firma` con orden 2 (la de quien recibe sigue en orden 1).
14. **Control hecho por la administradora (S8, temporal).** Si `reportes_diarios.hecho_por` tiene valor, `t10_contexto` y `t20_reglas` no corren: la persona, máquina, obra y fecha son las que ella escogió. Un celular no puede llenar esa columna (trigger `t01_hecho_por`). Al agregar, corregir o anular cualquier control, `t31_siguiente` vuelve a calcular la lectura inicial del siguiente de esa máquina. Si ese ya está en una cuenta de cobro, la administradora recibe un error y lo que llega del celular se guarda sin tocar la cuenta.
15. **Viaje y tanqueo creados por la administradora (24-dic-2026).** `viajes_material.hecho_por` y `tanqueos.hecho_por` funcionan igual que en la regla 14: con valor, no corren `t10_contexto`, `t15_obra_del_equipo` ni las reglas del tanqueo, y un celular no puede llenarlas. Se apagan con el mismo parámetro `controles_admin`. `capturado_en` es la hora en que pasó; un tanqueo sin hora queda a las 12:00 a. m. de su día y el panel y el recibo la dejan en blanco. Cuándo lo escribió ella es `recibido_en`. Un tanqueo sin hora atiende los pedidos de combustible de todo ese día.
16. **Firmar un viaje o un tanqueo en el panel (24-dic-2026).** Quien recibe (orden 1) y quien lo reporta (orden 2) pueden firmar en la pantalla del panel. No hay columna aparte: la imagen en `adjuntos` es la firma, y si la subió una administradora (`subido_por`) se hizo en el panel, a la hora de `creado_en`. No reemplaza una firma que ya esté.
17. **Día con la máquina parada (24-dic-2026).** `equipo_parado(equipo, rango)` dice si estuvo No apta, varada, en mantenimiento o fuera de servicio todo ese tiempo: sale de `auditoria` (`estado_manual`) y de las novedades críticas. Esos días no cuentan como control diario faltante, ni en `controles_faltantes` ni en `tablero_hoy`, ni en el Reporte general (`dias_parados`), que tampoco cuenta los domingos ni el día de hoy. El preoperacional y el resumen R3 no cambian.

## API para los clientes

| Llamada | Quién | Qué hace |
|---|---|---|
| `rpc('datos_campo')` | Campo | Todo lo que la app guarda para trabajar sin señal: perfil, asignación, equipo, plantilla con ítems aplicables, materiales, equipos y solicitudes (encargado, o quien tenga permiso de tanqueo: solo los de sus obras), `obras_tanqueo`, `obras_bodega` (encargado: obras activas), ítems configurables que le toca llenar (`campos_formulario`), parámetros |
| `rpc('enviar_preoperacional', {p})` | Operador, conductor, mecánico | Cabecera e ítems en una transacción; abre novedades, alerta y cambia el estado del equipo. Idempotente |
| `insert` + `on conflict (client_id)` | Campo | `reportes_diarios`, `tanqueos`, `viajes_material`, `solicitudes_combustible` |
| `upsert` en `envios_fallidos` (`on conflict (client_id)` actualiza) | Campo | Aviso de un reporte rechazado por el servidor. Cada persona escribe y lee solo los suyos |
| `select` en la vista `envios_sin_resolver` | Admin | Avisos cuyo reporte todavía no llegó, con nombre del operador, equipo y obra (aviso arriba de Reportes en el panel) |
| `rpc('asignar_operador')` | Admin | Operador o conductor → máquina, desde una fecha; la obra sale de la máquina. Cierra la asignación vigente de la persona y de la máquina |
| `rpc('asignar')` | Admin | Igual, con obra: para el encargado de combustible (obra sin máquina) |
| `rpc('ubicar_equipo')` | Admin | Mueve una máquina a otra obra desde una fecha; la asignación de su operador pasa con ella (la anterior queda cerrada) |
| `rpc('cambiar_operador', {p_equipo, p_perfil, p_desde?})` | Admin | HU-06 (S6). Lo que usa el panel: valida (persona activa: conductor (`volquetero`) para vehículos VC/VL y operador para máquinas de trabajo; el mecánico, cualquiera de los dos; máquina activa, con o sin obra fija; fecha no futura ni anterior al último cambio) y llama a `asignar_operador`; `p_perfil` null deja la máquina sin operador. Sin `p_desde`, ahora mismo |
| `rpc('historial_equipo', {p_equipo})` | Admin | HU-06 (S6). Obras (`ubicaciones_equipo`) y operadores (`asignaciones`) de la máquina con desde, hasta y quién hizo cada cambio, del más reciente al más viejo |
| `rpc('dar_vobo_preoperacionales')` | Admin | Autoriza a operar los RESTR.; ignora los demás. Sin firma guardada |
| `rpc('firmar_reportes_diarios')` | Admin | En desuso desde la HU-37: el panel ya no la llama |
| `rpc('firmar_por_obra', {p})` | Campo | HU-37. `client_id`, `nombre`, `cedula`, `firmado_en` y `reportes` (varios `client_id`). Idempotente; solo toca controles propios sin firma. `datos_campo` trae `firmas_pendientes` (60 días) |
| `rpc('firmar_en_panel', {p_reporte, p_papel, p_nombre?, p_cedula?})` | Admin | S8. `p_papel`: `operario` u `obra` (esta exige nombre y cédula). La imagen se sube antes con `subir-adjunto` desde la misma sesión; sin ella no hay firma. No reemplaza una firma ni firma un anulado |
| `rpc('mis_reportes', {p_dias?})` | Campo | HU-40. Lo propio de los últimos 60 días (máximo 300) de los cuatro tipos, con estado, recibo, `nota_correccion` y `firmas` (`orden`, `firmado`, `nombre`, `adjunto_id`): cuáles lleva y cuáles faltan. La imagen se ve con `adjunto-url` |
| `rpc('pedir_correccion_de', {p_tipo, p_client_id, p_nota})` | Campo | HU-40. Marca uno propio `a_revisar` con la nota. `p_tipo`: `control_diario`, `preoperacional`, `viaje` o `tanqueo`. `pedir_correccion` queda para apps anteriores |
| `rpc('correcciones_pedidas')` | Admin | HU-40. Reportes con un pedido de corrección sin atender, el más viejo primero |
| `rpc('reportar_novedad', {p})` | Operador, conductor, mecánico | HU-41. `client_id`, `capturado_en`, `tipo` y `descripcion`. Máquina y obra las pone el servidor. Abre la novedad y su alerta; nunca bloquea. Idempotente |
| `rpc('mis_novedades', {p_dias?})` | Campo | HU-41. `{bloqueo, novedades}`: si su máquina está No apta y lo que ha reportado (60 días), con lo que decidió la administradora |
| `rpc('bloquear_por_novedad', {p_id})` | Admin | HU-41. El equipo queda No apto; se libera con `cerrar_novedad` o `liberar_equipo` |
| `rpc('resolver_novedad', {p_id, p_cierre, p_nota})` | Admin | HU-41. `p_cierre`: `resuelta` o `descartada`, con nota obligatoria. Solo de campo y sin bloquear |
| `rpc('cerrar_novedad')` | Admin | Con orden de trabajo y mecánico; libera el equipo si era la última. Si era la última crítica, marca liberados los NO APTO del equipo |
| `rpc('liberar_equipo', {p_equipo, p_orden_trabajo, p_mecanico_nombre, p_corregida_en?})` | Admin | Liberar un No apto (18-dic-2026): cierra de una vez todas las novedades críticas abiertas del equipo con la misma orden de trabajo y mecánico (las no críticas siguen: queda Restringido si hay), marca el NO APTO como liberado y devuelve cuántas cerró. El operador sigue trabajando ese día sin repetir el preoperacional: la app lee `liberado_en` con señal, y el control diario capturado después de la liberación ya no se limita a varado o mantenimiento |
| `rpc('corregir_reporte')` | Admin | Corrección auditada. En `datos_extra` van solo los ítems que cambian: se suman a lo respondido y `null` borra (HU-33) |
| `rpc('guardar_campo_formulario', {p})` | Admin | HU-33 (S7). Crea (sin `id`) o edita un ítem; `activo: false` lo quita. El formulario y el tipo no cambian después de creado |
| `rpc('ordenar_campos_formulario', {p_ids})` | Admin | HU-33 (S7). El orden en que salen, de arriba a abajo |
| `rpc('crear_control_admin', {p})` | Admin | S8, temporal (parámetro `controles_admin`). Hace el control diario de un día que faltó, a nombre del operador: `reportes_diarios.hecho_por` dice quién lo hizo y va sin firmas. Idempotente por `client_id`; la lectura debe caber entre la del control anterior y la del siguiente |
| `rpc('dias_parados', {p_equipos, p_desde, p_hasta})` | Admin | S8. `[{equipo, fecha}]`: de lunes a sábado y hasta ayer, los días enteros con la máquina parada |
| `rpc('controles_faltantes', {p_desde, p_hasta})`, `rpc('contexto_control', {p_equipo, p_fecha})` | Admin | S8. Días de lunes a sábado con operador y máquina pero sin control, salvo los que la máquina estuvo parada todo el día (null = opción apagada); quién tenía la máquina ese día, su obra y las lecturas vecinas |
| `rpc('crear_viaje_admin', {p})`, `rpc('crear_tanqueo_admin', {p})` | Admin | 24-dic-2026. Crean el viaje o el tanqueo que no se reportó, a nombre de quien lo hizo y sin firmas. Idempotentes por `client_id`; puede haber varios al día. En el tanqueo, la lectura debe caber entre las de los tanqueos vecinos y un recibo repetido en la obra queda a revisar |
| `rpc('contexto_oficina', {p_equipo, p_fecha})` | Admin | 24-dic-2026. Lo que se propone al crearlos: obra, conductor, quién despacha y recibe, lecturas vecinas y cuántos hay ya ese día |
| `rpc('marcar_pago_tanqueos', {p_ids, p_pagado})` | Admin | HU-32 (S7). Marca quién pagó varios tanqueos a la vez (`null` = sin marcar), con auditoría; no toca los anulados y devuelve cuántos cambiaron |
| `rpc('cobro_pendiente', {p_desde, p_hasta, p_obra?, p_equipo?})` | Admin | HU-36 (S7). Lo que se puede cobrar: horas por máquina con su valor hora, viajes por máquina y recorrido con su valor, tanqueos por máquina o Bodega (`tanqueos`, aparte), cada uno con el `detalle` de sus reportes, en qué cuentas sin anular ya van esos reportes (solo aviso, no impide cobrarlos), cuántos controles no tienen horas válidas y el combustible del periodo. El destino del viaje es donde descargó o, si no lo dijo, la obra. Si el origen dice "Obra", el material salió de la misma obra y se muestra con su nombre ("OBRA MAHATES") |
| `rpc('crear_cuenta_cobro', {p})` | Admin | HU-36 (S7). Cierra la cuenta con los controles, viajes y tanqueos marcados y renglones escritos a mano. Cada tanqueo se cobra por su valor; sin precio no se cobra. El servidor vuelve a sumar las cantidades y no deja repetir un reporte dentro de la misma cuenta; sí puede ir en otra. El `id` lo genera el panel: reenviar no duplica. `numero` solo vale en la primera cuenta |
| `rpc('anular_cuenta_cobro', {p_id, p_motivo})` | Admin | HU-36 (S7). Anula con motivo. Sus reportes se pueden corregir otra vez, salvo los que siguen en otra cuenta |
| `rpc('cambios_reporte', {p_tabla, p_id})` | Admin | HU-23 (S6). Lee la auditoría de un reporte (`reportes_diarios`, `tanqueos`, `viajes_material`, `preoperacionales`): cada cambio con fecha, quién (nombre), motivo y, por campo, antes y después. La corrección y la anulación siguen por `corregir_reporte` (anular = `estado: anulado`; dar por revisado = `estado: enviado`) |
| `rpc('pedir_correccion', {p_client_id, p_nota})` | Operador | HU-12 (S6). Solo su propio reporte diario de hoy, no anulado; nota de 5 a 300 letras. Lo pasa a `a_revisar` con `motivo_revision = 'El operador pide corrección: …'` (queda en la auditoría como "Pedido del operador"). No cambia datos: la administradora corrige con `corregir_reporte` |
| `rpc('rendimiento_equipos', {p_desde, p_hasta, p_obra?})` | Admin | HU-24 (S5). Por equipo y periodo, todo calculado de los reportes: horas (control diario), días con standby y con novedad, galones, gal/h y km/gal de tanqueo a tanqueo (galones de cada tanqueo / horómetro u odómetro desde el tanqueo anterior con lectura; el primer tanqueo de cada máquina es la base; sin tramos, promedio del periodo y `tramos` = 0 = estimado; supone tanque lleno en cada tanqueo), km del periodo (lectura mayor menos menor), gal/día (menores, por día laborable lun–sáb), costo de combustible (valor del tanqueo o galones × precio), costo por hora y por km, valor hora cobrado (`tarifas_equipo`) y valor cobrado, utilización (horas / días laborables × `horas_jornada`), viajes, m³ y ciclo. No cuenta anulados; cuenta y señala los que están a revisar. La obra es la de cada reporte |
| `rpc('tablero_hoy', {p_obra?})` | Admin | HU-22 (S5). El día de la flota en un jsonb: equipos activos del peor estado al mejor (No apto y Restringido primero) con obra y operador; operadores, conductores y mecánicos con máquina sin preoperacional hoy, y operadores sin control diario; novedades abiertas (vencidas y críticas primero); preoperacionales RESTR. sin Vo.Bo.; controles diarios sin la firma de la obra; pedidos de combustible pendientes. "Hoy" = fecha de Colombia |
| `rpc('ejecutar_resumen', {p_clave, p_desde, p_hasta, p_dia_inicio})` | Admin | HU-29 (S5). Corre la función `resumen_<clave>(desde, hasta, dia_inicio)` del catálogo `resumenes` y devuelve sus filas en jsonb; el panel las pinta según `columnas` (`campo`, `titulo`, `formato`: texto, numero, decimal, pesos, porcentaje, fecha, alerta, y `detalle`: una lista por fila con sus propias `columnas`, que el panel abre por fila y el Excel saca en otra hoja; `total` las vuelve KPI). Sin función: `null`. Hay R1 flota por obra (con la lista de máquinas de cada obra: código, tipo, estado, operador), R2 novedades abiertas, R4 consumo contra el periodo anterior, R7 utilización y, desde HU-30 (S6), R3 cumplimiento por operador (días laborables con máquina contra días con preoperacional y con control diario), R5 semana por obra (horas, galones, viajes, m³, novedades abiertas y cerradas), R6 firmas de la obra (controles diarios sin firma o firmados después de `plazo_firma_dias`, 2) y R8 combustible despachado por obra y equipo contra el periodo anterior. Activar, ocultar y ordenar es editar `resumenes` (RLS admin); el corte de semana es `preferencias_tablero` de cada quien |
| `rpc('siguiente_codigo', {p_prefijo})` | Admin | Próximo código libre de un equipo menor (RAN-01…) |
| `rpc('guardar_equipo', {p})` | Admin | HU-05 (S5). Crea (sin `id`) o edita un equipo en una transacción: datos, obra (`ubicar_equipo`, si viene `obra_id`) y valor hora (si viene `tarifa_hora`; vacío la borra). Código y placa únicos. `activo = false` lo saca de su obra y suelta a su operador; no borra lo reportado. `obra_id` vacío la deja sin obra fija (su conductor sigue con ella, sin obra) |
| `rpc('guardar_obra', {p})` | Admin | HU-04 (S5). Crea o edita una obra (nombre único, dirección, contratista, responsable, inicio). `activa = false` la cierra con fecha si no tiene máquinas ni personas vigentes, y cierra sus permisos de tanqueo; `activa = true` la reabre |
| Edge Function `subir-adjunto` (POST multipart: `archivo`, `entidad`, `entidad_client_id`, `categoria`, `orden`) | Todos | Guarda el archivo y hace upsert en `adjuntos` por `(entidad, entidad_client_id, categoria, orden)`: reenviar no duplica. Proveedor `supabase` (bucket privado `evidencias`, ruta `año/mes/equipo/entidad_clientid_categoriaN.ext`). `firma_perfil` solo la administradora |
| Edge Function `usuarios` (POST JSON `accion`: `crear`, `nueva_clave`, `desactivar`, `activar`) | Admin (la función lo verifica) | HU-02/HU-03. Crea el acceso `usuario@dominio_usuarios` y el perfil (si falla el perfil, borra el acceso); al encargado de combustible y al mecánico los asigna a su obra con `asignar`. La clave (generada o escrita por ella) se devuelve una sola vez y no se guarda; `debe_cambiar_clave` queda en `false` porque la fija la administradora. Desactivar bloquea la entrada en Auth, pone `activo = false` y cierra su asignación y sus permisos de tanqueo vigentes; no borra nada. El rol, el nombre, la cédula y el teléfono se cambian directo en `perfiles` (RLS `admin_actualiza`) |
| Edge Function `adjunto-url` (GET `?id=`) | Quien puede ver el adjunto (RLS) | URL firmada de 10 minutos para mostrarlo; nunca se guarda |
| `marcar_novedades_vencidas()` | pg_cron | Cada 15 min |

## Fases siguientes (previstas, no creadas)

Se agregan con migraciones aditivas, sin tocar lo de Fase 1:

| Épica | Tablas | Enlace con lo actual |
|---|---|---|
| Mantenimiento (E12) | `ordenes_trabajo`, `planes_mantenimiento` | `novedades.orden_trabajo` (texto) pasa a FK; `equipos.proximo_mant_lectura` lo calcula el plan |
| Reporte del mecánico | `reportes_mantenimiento`, `trabajos_realizados` | Formato del mecánico; rol `mecanico` ya existe |
| Hoja de vida | vista sobre novedades + órdenes + tanqueos + lecturas | Sin tabla nueva |
| Telemetría (ADR-06) | `lecturas_telemetria`, `eventos_telemetria` | `equipos.dispositivo_externo_id`; horas de standby reales |
| Consumo fuera de rango (HU-25) | columnas de umbral en `tipos_equipo` o `equipos` | Alerta nueva en `tipo_alerta` |
