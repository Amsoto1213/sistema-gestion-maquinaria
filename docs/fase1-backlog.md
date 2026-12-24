# Fase 1 · Definición y Product Backlog

Sistema de Gestión de Maquinaria — H&N Constructores · Oct 10, 2026 · @Amilcar

## 1. Objetivo y visión

La Fase 1 entrega un backlog priorizado de 13 épicas y 32 ítems, la arquitectura base offline-first y un plan de 6 sprints con 3 releases. El MVP es: cada rol de campo reporta su trabajo desde el celular, con o sin internet, y la administradora lo ve consolidado en un panel.

**Visión del producto:** para la administradora de H&N, que hoy cruza talonarios, WhatsApp y Excel contra la plataforma GPS, el sistema da un registro único y confiable de lo que pasa con cada máquina, sin que el operador tenga que hacer más que lo mínimo.

**Lo que cambió tras la reunión con Nando** (afecta lo ya construido):

| Antes | Ahora | Impacto técnico |
| --- | --- | --- |
| 2 roles: admin y operador | 4 roles de campo + admin: operador de maquinaria, encargado de combustible, conductor de volqueta, mecánico (después) | Ampliar enum de roles, RLS por rol, una pantalla por rol |
| El operador elige obra, equipo y fecha | Obra, equipo y fecha salen de su asignación; no se editan | La administradora asigna; desaparece la regla de "primer uso" |
| Control diario con horómetro inicial, combustible y aceite | Solo horómetro final; combustible lo reporta el encargado | Inicial = último final del equipo, calculado en servidor |
| Firma del operador | Firma de la administradora al recibirlo, en el panel | Cambia el componente de firma y el modelo |
| Materiales con total del día | Hora de cargue y descargue, punto de descargue, firma del receptor | Propuesta: un registro por viaje |
| Sin preoperacional | Preoperacional obligatorio antes de trabajar | Nueva épica; formato FT-SST-001 v2 (oct-2026): cinco plantillas por familia de equipo, 234 ítems (92 críticos), concepto automático y cierre de novedades por mantenimiento |
| Offline en Fase 6 "si aplica" | Offline es requisito del MVP (Nando) | Decide la arquitectura: app de campo en Flutter con base local |
| Sin panel | Panel de la administradora + tabla de rendimiento | Nuevas vistas y cálculos en SQL |

El PDF por correo se descarta: todo se consulta en el panel. Fuera del alcance de este backlog inmediato: telemetría (Localizamos), hoja de vida, plan de mantenimiento y reporte del mecánico. Quedan como épicas posteriores, con el modelo de datos preparado para recibirlas.

## 2. Actores y roles

El sistema tiene 5 roles; cada rol de campo ve una sola pantalla con lo que le toca reportar y nada más.

| Rol | Quién es | Qué reporta / hace | Vinculado a |
| --- | --- | --- | --- |
| Administrador(a) | Administra obras, equipos, personal y reportes | Asigna, consulta, corrige, exporta, analiza rendimiento | Todas las obras |
| Operador de maquinaria | Opera excavadoras, retros, minicargadores, etc. | Preoperacional + control diario | 1 equipo y 1 obra (asignación vigente) |
| Encargado de combustible | Suministra combustible a las máquinas | Tanqueos de equipos mayores y menores; atiende solicitudes | 1 obra (por confirmar si son varias) |
| Conductor de volqueta | Transporta material a las obras | Preoperacional (vehículos) + viajes de material + solicitud de combustible | 1 volqueta y 1 o mas obras |
| Mecánico | Mantenimiento | Reporte de mantenimiento | Épica posterior |

**Roles Scrum adaptados** (equipo de una persona):

- **Product Owner:** Amilcar, único integrante del proyecto. Nando (dueño) y la administradora (usuaria del panel) son stakeholders: validan requisitos y prioridades.
- **Scrum Master y equipo de desarrollo:** Amilcar. Se conservan los eventos, pero cortos: planning de 1 h, review de 1 h con demo en campo, retro de 30 min, refinamiento semanal de 30 min. La daily se reemplaza por una bitácora diaria en ClickUp.
- **Usuarios piloto:** composición del equipo y obra asignada los define Nando — pendiente (ver Q4)

## 3. Épicas

Diez épicas entran al MVP y release 1.0; tres quedan para después, con el modelo de datos ya preparado.

| ID | Épica | Valor para H&N | Release |
| --- | --- | --- | --- |
| E1 | Acceso y roles | Cada persona ve solo lo suyo | R0.1 |
| E2 | Catálogos y asignaciones | Obra, equipo y fecha automáticos; trazabilidad de quién operó qué | R0.1 |
| E3 | Preoperacional | Ningún equipo arranca sin inspección | R0.2 |
| E4 | Control diario | Horas, standby y novedades por equipo y día | R0.1 |
| E5 | Combustible | Galones y costo por equipo, base del rendimiento | R0.1 |
| E6 | Materiales (volquetas) | Viajes, m3 y tiempos de ciclo por obra | R0.2 |
| E7 | Modo sin conexión | Funciona en obra sin señal (requisito de Nando) | R0.1 – R0.2 |
| E8 | Panel de la administradora | Ver el día de toda la flota sin cruzar papeles | R0.1 básico, R1.0 completo |
| E9 | Rendimiento de máquina | Consumo gal/h o km/gal, costo/h, utilización | R1.0 |
| E10 | Evidencias (fotos y firmas) | Fotos, firmas y adjuntos en Supabase Storage con respaldo en el NAS de H&N, visibles en el panel | R0.2 |
| E11 | Reporte del mecánico | Historial de mantenimiento | Posterior |
| E12 | Hoja de vida y mantenimiento preventivo | Alertas por horómetro | Posterior |
| E13 | Telemetría (Localizamos) | Cruce horómetro reportado vs. GPS | Posterior (spike temprano) |

## 4. Product Backlog

El backlog tiene 36 ítems y 153 puntos: 137 entran en los 6 sprints del plan y 11 quedan para después. El 22-dic-2026 se sumaron el Sprint 7 (HU-32 a HU-36, 29 puntos; ver `sprints/S7.md`) y el Sprint 8 (HU-37 a HU-41, 28 puntos; ver `sprints/S8.md`). Prioridad MoSCoW (M = Must, S = Should, C = Could). Puntos en escala Fibonacci, a recalibrar con la velocidad real del Sprint 1.

### E1. Acceso y roles

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-01 | Como usuario de campo quiero entrar con usuario y contraseña para no depender de un correo | Login por usuario (se rehace en Flutter; Auth usa un correo sintético usuario@hyn.local que la persona no ve). Sin red y con sesión previa, entra. Tras el login abre la pantalla de su rol | M | 2 | S1 |
| HU-02 | Como administradora quiero crear, desactivar y cambiar el rol de usuarios para controlar quién reporta | Crea con nombre, cédula, teléfono y rol (incluido el encargado de combustible). Clave inicial generada o escrita por ella, mostrada en ese momento para entregarla. Ve el usuario de todos; las claves no se pueden ver después (Auth las guarda cifradas). Desactivar bloquea el acceso sin borrar historial. En la misma ficha: restablecer clave (HU-03) y máquinas que puede tanquear (HU-31). Panel: página Personas; Edge Function `usuarios` | M | 5 | S4 |
| HU-03 | Como administradora quiero restablecer la contraseña de un usuario porque los operadores no tienen correo | Pone una clave nueva (generada o escrita por ella) a cualquier usuario cuando quiera, mostrada en ese momento; la anterior deja de servir. La clave la fija siempre la administradora: el usuario no la cambia al entrar (`debe_cambiar_clave` queda en falso; si H&N lo pide, la app puede exigir el cambio) | S | 2 | S4 |

### E2. Catálogos y asignaciones

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-04 | Como administradora quiero crear, editar y cerrar obras | Obra cerrada no aparece en asignaciones nuevas | M | 2 | S5 |
| HU-05 | Como administradora quiero gestionar equipos mayores y menores para que todo lo que consume combustible esté registrado | Código único AAA-NN. Clase mayor o menor. Unidad horas o km. Estado: operativo, varado, mantenimiento, fuera de servicio. Los menores no exigen operador ni horómetro. Menores (ranas, canguros, trompos): como no están en la codificación de H&N, al crearlos el sistema propone el siguiente código libre con prefijo por tipo (RAN-NN, CAN-NN, TRO-NN), editable por la administradora. Cada menor se marca físicamente con su código (calcomanía o pintura) para que el encargado lo identifique al tanquear | M | 3 | S5 |
| HU-06 | Como administradora quiero ubicar cada máquina en su obra y asignarle su operador con fecha de inicio para que el formulario salga prellenado (se asignan operadores a máquinas; la obra es la de la máquina) | Una asignación vigente por persona y por equipo (restricción en la base). Reasignar cierra la anterior con fecha. Historial consultable | M | 5 | S6 |
| HU-07 | Como administradora quiero cargar los 21 equipos, el personal y sus asignaciones desde el maestro de equipos del formato v2 para arrancar el piloto | Importa la hoja EQUIPOS del FT-SST-001 v2 (CSV): 21 equipos con su familia de formato y operador asignado. No carga y reporta la serie duplicada (MN-04 / RC-03). Carga con aviso: placas pendientes (VOL-02, VOL-03), motor faltante (MN-01) y códigos que la hoja GPS usa distinto (CM-01 = VH-01, CMT-02 = VH-02, MN-02 duplicado), para que H&N los unifique. EXC-1 a EXC-3 se cargan tal cual. Dic-2026: también lee la codificación de H&N (25 equipos), pasa EXC-1 a EXC-01 y usa el motor y la serie de la tarjeta o la póliza (ver S4.md) | M | 3 | S1 |

### E3. Preoperacional

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-08 | Como operador o conductor quiero diligenciar el preoperacional al inicio de la jornada para dejar constancia del estado del equipo | Formato FT-SST-001 v2 (oct-2026), una plantilla por familia del equipo: volquetas y camiones (VC, 60 ítems), vehículos livianos (VL, 39), excavadoras (EX, 47), maquinaria sobre llantas (ML, 49) y compactadores (CP, 39). Encabezado automático: equipo, marca, línea, placa, modelo, motor, serie, obra, fecha, operador con C.C. y licencia o certificado (número y vencimiento), próximo y último mantenimiento. El operador confirma el horómetro o km al iniciar, prellenado con el último final (si lo corrige, queda a revisar). Cada ítem: B / M / N/A, con botón "Todo bueno" por sección; los ítems de otro tipo de máquina (p. ej., "Retroexcavadora: estabilizadores") se ocultan y quedan N/A. Observación y foto obligatorias en cada M. Concepto calculado: NO APTO si hay un crítico en M, RESTR. si hay otro M, APTO si no; con ítems sin calificar queda en borrador (INCOMP.) y no se envía. Firma del operador. El Vo.Bo. lo da la administradora (supervisora y líder de maquinaria) en el panel con su firma guardada, como en HU-11: llega Pendiente de Vo.Bo. y pasa a Con Vo.Bo. Con RESTR., la app le indica al operador que opere solo con autorización de ella, y su Vo.Bo. queda como esa autorización. Si no hay señal, el operador la pide por teléfono y ella la registra después en el panel con la hora en que la dio. Solo equipos mayores: los menores no llevan preoperacional (salen del almacén). El horómetro o km al terminar sale del control diario (HU-11). Uno por equipo y día. Funciona sin red. | M | 8 | S3 |
| HU-09 | Como administradora quiero que el preoperacional bloquee el equipo y me alerte cuando reporta fallas, como exige el SG-SST | Las alertas de Fase 1 son las que reporta el preoperacional (pregunta 11). NO APTO (un crítico en M; cada formato v2 los trae marcados, 92 en total): la app le indica al operador que no opere, el equipo pasa a No apto y llega una alerta inmediata. RESTR. (solo ítems no críticos en M): alerta para que autorice con su Vo.Bo. y plazo de corrección de 72 h. En el celular el bloqueo es inmediato aunque no haya señal; la alerta llega cuando sincroniza. Canal: bandeja del panel con contador, en tiempo real. Solo la administradora libera un equipo No apto, registrando orden de trabajo y mecánico (botón **Liberar equipo** en Novedades: cierra todas las críticas; el operador sigue ese día sin repetir el preoperacional, decisión de Amilcar del 18-dic-2026) | M | 3 | S3 |
| HU-10 | Como administradora quiero editar las plantillas de inspección por tipo de equipo | Agrega, quita y marca ítems críticos sin tocar código. Mientras tanto, las cinco plantillas del v2 (234 ítems) se cargan por SQL desde el Excel: son datos, no código | S | 5 | Después |
| HU-28 | Como administradora quiero seguir cada novedad del preoperacional hasta su corrección para cerrar el ciclo falla → reparación → liberación | Cada ítem en M abre una novedad. Lista por equipo con antigüedad. Las de RESTR. vencen a las 72 h y generan alerta. Se cierran con número de orden de trabajo, mecánico y fecha. Historial por equipo, base de la hoja de vida (E12) | S | 2 | S6 |

### E4. Control diario

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-11 | Como operador quiero reportar mi día con lo mínimo para no perder tiempo | Obra, equipo y fecha prellenados y bloqueados. Solo horómetro o km final; debajo, en pequeño, "Horas trabajadas: X" contra el último final. Final mayor o igual al anterior y máximo 24 h de diferencia. ¿Hubo standby? Sí / No (sin horas: las dará la telemetría). Novedades (varado, varado por combustible, pinchado, mantenimiento, otro con texto), observaciones. Sin firma de receptor en la app: al llegar, el reporte queda Pendiente de firma. La administradora dibuja su firma una sola vez en su perfil del panel; al pulsar Firmar (en uno o en varios seleccionados) se le asigna esa firma guardada con fecha y hora y el reporte pasa a Firmado. Cada reporte apunta a la versión de firma usada: si ella la cambia después, lo ya firmado no se altera. Fotos opcionales. Sin combustible, aceite, ubicación ni labor: la obra sale de su asignación. Uno solo por operador y día: enviado el del día, la app muestra el reporte en lugar del formulario; la base lo impide con un índice único. Solo se habilita con el preoperacional del día enviado (aunque sea sin señal); si quedó No apto, solo admite la novedad varado o mantenimiento. Regla activa desde S3, cuando existe HU-08 | M | 5 | S1 |
| HU-12 | Como operador quiero ver el reporte que ya envié hoy y pedir su corrección si me equivoqué | Ve el reporte enviado en solo lectura. Si hay error, lo marca para revisión con una nota y la administradora lo corrige (HU-23) | S | 2 | S6 |

### E5. Combustible

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-13 | Como encargado de combustible quiero registrar cada tanqueo en segundos para no llenar talonarios | Obra automática (un encargado por obra), fecha y hora automáticas. Dos pestañas: Equipos y Equipos menores, con buscador por código o placa. Horómetro o km actual obligatorio en mayores, opcional en menores. ACPM o gasolina, galones exactos (obligatorio, con un decimal), valor. Despachado por = él. Entregado a = operador asignado (prellenado, editable). Firma de quien recibe. Hasta 4 fotos | M | 8 | S4 |
| HU-14 | Como encargado quiero ver las solicitudes de combustible pendientes para atenderlas en orden | Lista por antigüedad. Al registrar el tanqueo del equipo la solicitud se cierra | C | 3 | S4 |
| HU-31 | Como administradora quiero autorizar a un operador (o a un encargado) para tanquear las máquinas que yo elija, para cubrir obras sin encargado | Permiso por persona y máquina (una o varias; por obra hasta el 21-dic-2026, cuando Amilcar pidió que fuera por máquina y que los permisos por obra se cerraran), con desde y hasta, que solo da la administradora desde la ficha de la persona (HU-02). El operador autorizado ve sus dos pantallas en dos pestañas abajo: la de su máquina (Control diario o Viajes) y "Tanquear", la del encargado con sus máquinas autorizadas y sus pedidos (pestaña desde el 18-dic, a pedido de Amilcar; antes era un botón arriba). La obra sigue saliendo de la máquina. Un tanqueo de una máquina no autorizada no se rechaza: llega a revisar con motivo. Tanquear su propia máquina (despachado por = entregado a) también llega a revisar. Sirve también para un encargado que atiende máquinas de otras obras: todo lo de su obra más las máquinas de sus permisos; lo demás, a revisar. Migraciones `permisos_tanqueo` y `permiso_tanqueo_por_maquina`, prueba SQL y `modelo-datos.md` | S | 5 | S4 |
| HU-32 | Como administradora quiero saber quién pagó cada tanqueo para descontar lo que ya pagó H&N | La administradora lo marca en el panel (desde el 22-dic el celular ya no lo pregunta); mientras tanto sale "Sin marcar" y no se le carga a nadie. Se cambia en uno, con motivo, o en varios a la vez. Lista y Excel con galones y valor por quién pagó | M | 3 | S7 |
| HU-33 | Como administradora quiero crear y quitar los ítems que diligencian los operadores para tener los datos que me piden en las cuentas | Página Formularios: ítems del control diario, el tanqueo y el viaje, con nombre, tipo, obligatorio, orden, quién lo llena y para qué tipos de máquina o máquinas específicas. Salen en el celular con o sin señal, en el detalle, en la corrección con motivo y en el Excel. Quitar conserva lo respondido; un reporte sin un ítem obligatorio llega igual y dice "sin responder" | M | 8 | S7 |
| HU-34 | Como administradora quiero el recibo de horas, los tanqueos a bodega y avisos de datos dudosos para cruzar con los recibos en papel | Recibo opcional en el control diario. Tanqueo a Bodega, solo del encargado: en su obra, sin máquina ni horómetro y sin contar en el consumo. Llegan a revisar un horómetro menor que el del tanqueo anterior y un recibo repetido | M | 5 | S7 |
| HU-35 | Como administradora quiero el reporte general de una máquina o de una obra para no armarlo a mano en Excel | Por obra o máquina y fechas: horas, tanqueos, viajes, días sin registro (con domingos y festivos), recibos por buscar con pistas y combustible con lo pagado por H&N. Excel con las mismas hojas y firmas. Da los totales de los tres archivos de H&N de dic-2026 | M | 8 | S7 |
| HU-36 | Como administradora quiero sacar la cuenta de cobro desde el reporte general para no armarla a mano ni cobrar dos veces | Consecutivo, a quién, periodo y detalle por recibo, con valor hora, valor por viaje y otros renglones. Al cerrarla los valores quedan fijos y sus reportes marcados como cobrados. Un reporte puede ir en varias cuentas; el panel avisa en cuáles (Amilcar, 23-dic-2026). Se anula con motivo. Excel y PDF. Se marca uno por uno cada control, viaje y tanqueo; los tanqueos empiezan sin marcar (Amilcar, 23-dic-2026) | M | 5 | S7 |
| HU-37 | Como administradora quiero que el control diario lo firmen el operario y el representante de la obra para que sirva de soporte | Los dos firman con el dedo en el celular del operario; del representante se escriben nombre y cédula, y el celular los recuerda. Si no está, el reporte sale igual y después firma varios días de una vez, también sin señal. Si cambia la lectura o el standby antes de enviar, se vuelve a firmar. En el panel ya no hay botón Firmar: se ven las dos firmas y qué está sin firma | M | 5 | S8 |
| HU-38 | Como administradora quiero que cada reporte tenga número propio para citarlo en los comprobantes | Número del servidor que no cambia; si hay recibo en papel se usa ese. Conductor y encargado también firman | M | 5 | S8 |
| HU-39 | Como administradora quiero sacar los comprobantes en Word para enviarlos con la cuenta de cobro | Recibos de horas, viajes y tanqueos con membrete de H&N, solo al pedirlos y con fechas libres. Avisa antes cuántos van sin firma o por revisar. Lo que falta va en blanco | M | 8 | S8 |
| HU-40 | Como usuario de campo quiero pedir la corrección de cualquier reporte mío | Viajes, tanqueos, preoperacional y días anteriores. Corregir un dato firmado pide firmar de nuevo; las firmas anteriores quedan en el historial | M | 5 | S8 |
| HU-41 | Como persona de campo quiero reportar un daño o inconveniente en cualquier momento de la jornada | Operador, conductor y mecánico, desde la pestaña **Novedades** de la app: qué pasó y fotos opcionales; máquina, obra y hora automáticas; funciona sin señal. Le llega una alerta a la administradora, que decide: bloquear el equipo, marcar resuelta o descartar con motivo. Reportar no bloquea. Nada se borra: el historial del panel filtra por máquina, fecha y resultado, y la persona ve qué se decidió | M | 5 | S8 |

### E6. Materiales (volquetas)

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-15 | Como conductor de volqueta quiero registrar cada viaje para que quede constancia de lo entregado | Vehículo, obra y fecha automáticos. Material (lista + Otro), cantera, m3. Hora de cargue y de descargue con botón "Ahora". Abscisa o punto de cargue y de descargue. Nombre y firma de quien recibe (cualquier persona en obra, nombre en texto libre). Fotos. Total de viajes y m3 del día calculados | M | 5 | S4 |
| HU-16 | Como conductor quiero un botón de "Solicitar combustible" para no tener que llamar | Nota opcional. Llega al encargado y al tablero. Funciona sin red (se envía al reconectar) | S | 3 | S4 |

### E7. Modo sin conexión

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-17 | Como usuario de campo quiero instalar la app y abrirla sin internet | Se instala desde Play Store (prueba interna) o APK. Abre en modo avión con su asignación y catálogos en la base local | M | 5 | S2 |
| HU-18 | Como usuario de campo quiero guardar el reporte sin señal y que se envíe solo después | Cola local con UUID por reporte. Reintenta al abrir la app, al volver la red y en segundo plano aunque la app esté cerrada. Un reenvío no duplica. Estado visible: pendiente o enviado. Nada se pierde al cerrar la app | M | 8 | S2 |
| HU-19 | Como usuario de campo quiero tomar fotos y firmas sin señal | Se comprimen a menos de 500 KB y quedan en el almacenamiento de la app; suben al almacenamiento de evidencias (HU-27) después del reporte y se borran del celular solo cuando el servidor confirma | M | 5 | S3 |
| HU-20 | Como usuario de campo quiero ver mis últimos reportes y su estado de envío | Últimos 7 días, con indicador pendiente / enviado / error | S | 2 | Después |

### E8. Panel de la administradora

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-21 | Como administradora quiero consultar y exportar los reportes para dejar el Excel manual | Filtros: tipo, obra, equipo, persona, fechas. Exporta a Excel | M | 5 | S2 |
| HU-22 | Como administradora quiero ver el día de la flota en una pantalla | Equipos por estado, con No apto y Restringido primero. Quién no ha enviado preoperacional o control diario. Novedades abiertas y vencidas. Preoperacionales pendientes de Vo.Bo., los RESTR. primero. Controles diarios pendientes de firma. Solicitudes de combustible | M | 8 | S5 |
| HU-23 | Como administradora quiero ver el detalle de un reporte y corregirlo o anularlo con motivo | Fotos y firma visibles. Cada cambio guarda quién, cuándo, valor anterior y motivo | S | 5 | S6 |
| HU-29 | Como administradora quiero elegir qué resúmenes ver y cómo se corta la semana para adaptar el tablero sin pedir cambios | Catálogo de resúmenes: activar, ocultar y ordenar desde el panel. Corte semanal: calendario (lun–dom), día de inicio propio o rango libre; se guarda como preferencia. Componente genérico (KPI + tabla + exportar). Incluye R1, R2, R4 y R7 | M | 5 | S5 |
| HU-30 | Como administradora quiero los resúmenes de cumplimiento, semana por obra, Vo.Bo. y combustible despachado | R3, R5, R6 y R8 como funciones SQL sobre las tablas existentes, con el corte semanal de HU-29 y filtros de obra, equipo y operador. Exportables | S | 3 | S6 |

**Catálogo inicial de resúmenes** (Q10, adoptado el 11 de octubre de 2026)

| Resumen | Qué muestra | Fuente | HU |
| --- | --- | --- | --- |
| R1 · Flota por obra | Equipos APTO / RESTR. / NO APTO en cada obra activa | preoperacionales, asignaciones | HU-29 |
| R2 · Novedades abiertas | Antigüedad y tipo; resalta las que vencen en menos de 24 h | novedades | HU-29 |
| R3 · Cumplimiento por operador | % de días con preoperacional y control diario enviados | preoperacionales, reportes\_diarios | HU-30 |
| R4 · Consumo por equipo | Galones, horas o km, gal/h o km/gal, contra el periodo anterior | v\_rendimiento\_equipo | HU-29 |
| R5 · Semana por obra | Horas, galones, viajes, m3, novedades cerradas vs. abiertas; exportable | varias | HU-30 |
| R6 · Disciplina de Vo.Bo. | Reportes sin firma y firmados fuera de plazo | preoperacionales, reportes\_diarios | HU-30 |
| R7 · Utilización de flota | Horas trabajadas / horas disponibles por equipo | v\_rendimiento\_equipo | HU-29 |
| R8 · Combustible despachado | Galones por obra y equipo contra el periodo anterior; insumo para conciliar con el proveedor | tanqueos | HU-30 |

El catálogo es configurable: la administradora activa, oculta y ordena resúmenes desde el panel sin intervención técnica. Un resumen nuevo es una función SQL más una fila en resumenes; el panel lo pinta con el componente genérico y no hay que desplegar la app de campo. El corte semanal lo elige ella: semana calendario (lunes a domingo), semana con día de inicio propio (por ejemplo jueves a miércoles, para cuadrar con el corte de obra) o rango libre de fechas. Por defecto no hay envío automático por correo (queda para después de la 1.0) y los resúmenes de combustible se filtran también por operador.

### E9. Rendimiento de máquina

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-24 | Como administradora quiero una tabla de rendimiento por equipo y periodo para decidir con datos | Horas trabajadas, días con standby, galones, gal/h o km/gal (promedio del periodo: galones despachados / horas o km del periodo) (menores sin horómetro: gal/día), costo de combustible, costo de combustible por hora, utilización, días con novedad. Volquetas: viajes, m3, ciclo promedio. Filtro por obra y fechas. Exportable | M | 8 | S5 |
| HU-25 | Como administradora quiero una alerta cuando un equipo consume fuera de su rango | Umbral por equipo o tipo, editable | C | 3 | Después |

### E10. Evidencias

| ID | Historia | Criterios de aceptación | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| HU-27 | Como administradora quiero que fotos, firmas y adjuntos queden guardados y respaldados para consultarlos desde el panel | Bucket privado `evidencias` de Supabase Storage, ruta año / mes / código de equipo. Sube una Edge Function; la app no toca el bucket. La base guarda la ruta, no URLs. Nombre con el client\_id: un reintento reemplaza, no duplica. El panel muestra miniaturas y foto completa con URL temporal. Copia de respaldo en el NAS de H&N (ADR-03) | M | 5 | S3 |

### Habilitadores técnicos y spikes

| ID | Ítem | Criterio de terminado | Prio | Pts | Sprint |
| --- | --- | --- | --- | --- | --- |
| T-01 | Poner al día Supabase: migraciones versionadas en el repo (Supabase CLI), entornos dev y prod separados | El esquema de prod se reconstruye desde el repo sin pasos manuales | M | 3 | S1 |
| T-02 | Migrar al modelo nuevo (sección 6) | Migración aplicada en dev con pruebas de RLS por rol | M | 5 | S1 |
| T-03 | CI en GitHub Actions: tipos, lint, pruebas, build; previews en Vercel | Un PR en rojo no se puede fusionar | S | 3 | S2 |
| T-04 | Base del proyecto Flutter: estructura, supabase\_flutter, drift, build de APK en CI | APK instalado en un Android de gama baja que inicia sesión y guarda un registro en modo avión | M | 3 | S1 |
| S-02 | Spike telemetría: reunión con Localizamos con el cuestionario de API | Respuestas por escrito; decisión de ruta de integración | S | 1 | Cuando H&N la agende |

## 5. Definition of Ready y Definition of Done

Una historia no entra a un sprint sin cumplir la DoR, y no se demuestra en la review sin cumplir la DoD.

**Definition of Ready (lista para el sprint)**

- [ ] Escrita como "Como… quiero… para…" con criterios de aceptación verificables
- [ ] Campos del formulario confirmados por H&N (talonario físico o boceto aprobado por la PO)
- [ ] Comportamiento sin conexión definido (qué pasa si no hay red)
- [ ] Tablas y políticas RLS afectadas identificadas
- [ ] Dependencias resueltas: datos, accesos, respuestas del cliente
- [ ] Estimada y cabe en un sprint (máximo 8 puntos; si no, se divide)

**Definition of Done (terminada)**

- [ ] Código en `main` por pull request con checklist de autorrevisión
- [ ] `tsc` y flutter analyze sin errores, CI en verde
- [ ] Pruebas: esquemas Zod y cálculos con pruebas unitarias; RLS probada por rol con usuarios de prueba
- [ ] Migración versionada en el repo y aplicada en dev
- [ ] Probada en un Android de gama baja, a pleno sol y en modo avión (envío diferido sin duplicados)
- [ ] Desplegada (APK de prueba interna o preview de Vercel) y mostrada a la PO
- [ ] Sin secretos en el front ni en Git
- [ ] Changelog y documento de contexto actualizados

## 6. Arquitectura base

La app de campo se construye en Flutter con base local SQLite: el celular guarda todo primero y una cola lo envía a Supabase cuando hay señal; el servidor decide obra, equipo y validaciones. El panel de la administradora sigue en React.

&#91;embedded content: arquitectura offline-first · celular, Supabase, panel y telemetría futura\]

El celular escribe primero en su cola local; con señal, Postgres fija obra y equipo y descarta duplicados. Las fotos pasan por una Edge Function al bucket `evidencias` de Supabase Storage y en la base queda solo su ruta; una copia nocturna va al NAS de la oficina. El panel lee de la misma base, y Localizamos se conectará después sin cambiar el flujo.

### Stack

| Capa | Tecnología | Cambio |
| --- | --- | --- |
| Panel de la administradora | React, Vite, TypeScript, Tailwind 4, react-hook-form + Zod, TanStack Query | Nuevo: el proyecto arranca de cero (ADR-07); el código anterior queda en el tag legacy-formularios-v0 como referencia |
| App de campo | Flutter (Android primero): supabase\_flutter, drift (SQLite), workmanager, cámara con compresión, panel de firma | Nuevo; reemplaza los formularios hechos en React |
| Backend | Supabase: Postgres, Auth, RLS, Storage, Edge Functions | Igual |
| Archivos | Supabase Storage (bucket privado `evidencias`) con respaldo nocturno al NAS UGREEN de la oficina | Decidido el 16-dic-2026 (ADR-03); reemplaza la idea de SharePoint |
| Calidad | Vitest y flutter\_test, pruebas de RLS (pgTAP o SQL), GitHub Actions | Nuevo |
| Despliegue | GitHub privado; Vercel Pro (panel); Play Store prueba interna o APK (app); Supabase dev y prod | Separar entornos |

### Reglas del modo sin conexión

1. Cada reporte se guarda en SQLite (drift) con un `client_id` (UUID) y `capturado_en` (hora del celular) antes de intentar enviarlo.
2. La cola se vacía al abrir la app, al volver la red y en segundo plano con WorkManager, aunque la app esté cerrada.
3. El servidor inserta con `on conflict (client_id) do nothing`: reenviar nunca duplica.
4. Un reporte que llega tarde y choca con otro (por ejemplo, horómetro menor que el último) se guarda marcado **a revisar**, no se rechaza: rechazar un reporte offline es perder el dato.
5. Sin red, la app usa la sesión, el perfil, la asignación y los catálogos guardados en la base local. Si al reconectar el token no se puede renovar, pide login y conserva la cola.
6. Fotos y firmas se comprimen y quedan en el almacenamiento de la app hasta que su reporte se envía; el sistema no las borra como la caché de un navegador.

### Fotos y adjuntos en Supabase Storage

Fotos, firmas y adjuntos se guardan en el bucket privado `evidencias` de Supabase Storage y la tabla `adjuntos` guarda su ruta. Nadie toca el bucket directo: lo hacen dos Edge Functions con la service role.

1. La foto se comprime y queda en el celular junto al reporte.
2. Con señal, la cola envía primero el reporte y luego cada archivo a la Edge Function `subir-adjunto`.
3. La función valida la sesión y que el reporte sea del usuario, y guarda el archivo en `año/mes/código/entidad_clientid_categoriaN.ext`. Si ya existe, lo reemplaza: un reintento no duplica.
4. Registra en `adjuntos` la ruta (`ruta_storage`). El celular borra su copia solo cuando recibe esa confirmación.
5. El panel pide miniaturas y fotos a la función `adjunto-url`, que devuelve una URL firmada que vence pronto; por eso la base guarda la ruta y no la URL.

**Respaldo en el NAS UGREEN de la oficina.** Supabase Pro respalda la base a diario, pero no los archivos del bucket. Cada noche un contenedor del NAS copia lo nuevo del bucket (API S3 de Storage) y un `pg_dump` de la base de prod. Las claves viven solo en el NAS, nunca en Git ni en la app. Es la copia fuera de la nube si se pierde el proyecto o se borra algo por error.

Por qué no SharePoint (16-dic-2026, con el visto bueno de Nando): una sola plataforma que ya funciona en prod desde S3, sin App Registration ni secretos de Entra que venzan, y sin depender de la administración del Microsoft 365. El costo de Storage para el volumen esperado (fotos < 500 KB, mil fotos < 0,5 GB) cabe en el plan Pro. Las columnas `drive_id`, `item_id` y `web_url` de `adjuntos` quedan sin uso; si algún día se migra, la columna `proveedor` lo permite sin rehacer el esquema.

### Modelo de datos (T-02)

Desde el 11 de octubre de 2026 el proyecto arranca de cero (ADR-07). El modelo completo de Fase 1 está en supabase/migrations del repo, probado con 53 comprobaciones de reglas y RLS sobre Postgres 16, y explicado en docs/modelo-datos.md. Además de lo que resume la tabla: el estado del equipo se calcula (el estado manual de la administradora frente a las novedades abiertas, gana el de mayor prioridad); una novedad abierta se reutiliza si el operador reporta el mismo ítem al día siguiente; los límites que pueden cambiar (72 h, 24 h, exigir preoperacional) viven en una tabla de parámetros; y la app de campo baja todo lo que necesita sin señal con una sola llamada (datos\_campo).

| Tabla | Cambio |
| --- | --- |
| perfiles | Rol: admin, operador, combustible, volquetero, mecánico. C.C., teléfono y licencia de conducción o certificado de competencia (número y vencimiento) para el encabezado del preoperacional |
| firmas (nueva) | Perfil, imagen de la firma (en adjuntos), creada\_en, vigente. Una vigente por perfil; las anteriores se conservan porque los reportes firmados las referencian. Solo su dueña puede usarla (RLS). Sirve para el control diario y para el Vo.Bo. del preoperacional |
| asignaciones (nueva) | Persona, equipo, obra, desde, hasta. Índice único parcial: una vigente por persona y una por equipo |
| equipos | Clase (mayor / menor), prefijo de código por tipo (RAN, CAN, TRO) para autogenerar el de los menores, unidad (h / km / ninguna), estado, `dispositivo_externo_id` para telemetría. Se quita operador asignado (lo da asignaciones). Familia de formato (VC, VL, EX, ML, CP; vacía en menores), que elige la plantilla. Próximo mantenimiento (h o km) y fecha del último, que llena la administradora hasta que exista E12 |
| plantillas\_inspeccion, preoperacionales, preoperacional\_items (nuevas) | Cinco plantillas del FT-SST-001 v2 (VC, VL, EX, ML, CP; 234 ítems, 92 críticos), versionadas: un cambio crea versión nueva y lo ya enviado conserva la suya. Por ítem de plantilla: sección, orden, texto, crítico y tipo de máquina al que aplica (vacío = todos). Por ítem respondido: B / M / N/A, observación y foto. Por preoperacional: versión de plantilla, horómetro o km al iniciar (y si el operador lo corrigió), concepto (APTO, RESTR., NO APTO), firma del operador, Vo.Bo.: vobo\_por, vobo\_en y firma\_id de la administradora (vacío = Pendiente de Vo.Bo.); en RESTR., autorizado\_en guarda la hora real si la autorización se dio por teléfono y turno (opcional, hoy sin uso, por si lo adoptan) |
| novedades (nueva) | Preoperacional, ítem, equipo, crítico, descripción, estado (abierta / cerrada), vence\_en (72 h en RESTR.; vacío en NO APTO, que bloquea hasta cerrarse), orden de trabajo, mecánico, corregida\_en, cerrada\_por. Cerrar la última novedad crítica devuelve el equipo a operativo |
| alertas (nueva) | Tipo (no\_apto, restringido, novedad\_vencida), equipo, preoperacional o novedad de origen, creada\_en, vista\_en. Las crean un trigger al recibir el preoperacional y un job programado (pg\_cron) para las vencidas; el panel las escucha por Realtime |
| resumenes (nueva) | Catálogo del tablero: clave, nombre, descripción, función SQL que lo calcula, columnas a mostrar, activo, orden. Activar, ocultar u ordenar es editar la fila; un resumen nuevo es una función más una fila |
| preferencias\_tablero (nueva) | Perfil, modo de semana (calendario / día de inicio / rango libre), día de inicio (1–7). Las funciones de resumen reciben el día de inicio y agrupan con fecha − ((isodow − día\_inicio + 7) % 7) |
| reportes\_diarios | Sin combustible, aceite, ubicación ni labor. Horómetro inicial lo llena el servidor. Standby como sí/no; las horas de standby vendrán del dispositivo. Recepción: firmado\_por, firmado\_en y firma\_id (versión usada); null = Pendiente de firma. Índice único por operador y fecha, sobre los enviados (un segundo reporte del día se guarda a revisar) |
| tanqueos | Entregado a, firma del receptor, solicitud atendida |
| viajes\_material | Un registro por viaje: hora de cargue y descargue, punto de cargue y descargue, receptor. La obra es la de la volqueta (16-dic-2026, PO); el conductor no la elige. Vista de resumen diario |
| solicitudes\_combustible (nueva) | Equipo, solicitante, nota, estado, tanqueo que la cierra |
| auditoria (nueva) | Quién, cuándo, tabla, valor anterior, valor nuevo, motivo |
| Todas las de reportes | `client_id` único, `capturado_en`, `recibido_en`, estado (enviado, a revisar, anulado) |
| adjuntos | Reporte (tipo y client\_id), categoría (foto, firma, adjunto), orden, proveedor (hoy siempre supabase), ruta\_storage, tamaño. Único por reporte, categoría y orden. No guarda URLs de descarga |
| v\_rendimiento\_equipo (vista) | Cálculos de HU-24 en SQL, no en el front |

Obra, equipo y fecha los fija un trigger desde la asignación vigente en `capturado_en`; lo que mande el cliente en esos campos se ignora.

**Consumo de combustible.** H&N no tanquea siempre a tanque lleno; desde ahora el despacho se reglamenta por galones exactos. Por eso el consumo se calcula como promedio del periodo: galones despachados del periodo / horas (o km) trabajadas del periodo. Un tanqueo suelto no da consumo; el error de los llenados parciales se diluye con el tiempo, así que la cifra es confiable en ventanas de varias semanas y el panel lo indica en periodos cortos.

### Decisiones de arquitectura (ADR)

| ADR | Decisión | Alternativas descartadas | Se revisa si |
| --- | --- | --- | --- |
| 01 | App Flutter offline-first con cola de salida en SQLite (drift) | PWA con IndexedDB (versión anterior); motor de sincronización (PowerSync, ElectricSQL) | Aparece un operador con iPhone (poco probable): Flutter compila para iOS, pero distribuir requiere cuenta Apple Developer |
| 02 | Obra, equipo y fecha los asigna el servidor | El operador los elige (versión anterior) | — |
| 03 | Fotos, firmas y adjuntos en Supabase Storage (bucket privado `evidencias`), con respaldo nocturno al NAS UGREEN de la oficina. Decidido el 16-dic-2026 con el visto bueno de Nando; antes decía SharePoint | SharePoint de H&N vía Microsoft Graph (otra plataforma, App Registration y secretos que vencen, depende del administrador del Microsoft 365) | El volumen de fotos supera la cuota del plan Pro o H&N exige tener los archivos en Microsoft 365: la columna `proveedor` permite migrar |
| 04 | Un registro por viaje de volqueta | Un registro por día con totales | — (confirmado por H&N) |
| 05 | Panel web en React, separado de la app de campo; ambos sobre la misma base | Flutter web para todo | Mantener dos frontends pesa más que hacer tablas y exportes en Flutter web |
| 06 | Telemetría en tablas aditivas; nada del MVP depende de ella | Esperar la API antes de construir | Localizamos entrega API o exportación |
| 07 | Reinicio desde cero: monorepo limpio (apps/campo, apps/panel, supabase) con el modelo completo en migraciones versionadas y probadas; el código v0 queda en el tag legacy-formularios-v0. Cada sprint arranca con un chat de Claude Code que lee CLAUDE.md y docs/sprints/S\<n>.md | Migrar por partes el esquema v0.1 y los formularios en React, que ya no encajaban con Flutter, el modo sin conexión ni los roles nuevos | — |

La cola es suficiente porque los formularios solo agregan registros: nadie edita el mismo dato desde dos celulares, así que no hace falta un motor de sincronización bidireccional.

## 7. Plan de sprints y releases

Seis sprints de 2 semanas llevan a la release 1.0 el 22 de enero de 2027, con un piloto en campo desde el 13 de noviembre. Fechas tentativas: suponen validar este backlog con Nando la semana del 12 de octubre, saltan los festivos de lunes y un receso de obra del 24 de diciembre al 11 de enero (por confirmar). Capacidad supuesta: unos 21 puntos por sprint.

| Sprint | Objetivo | Ítems | Pts | Demo en la review |
| --- | --- | --- | --- | --- |
| S1 | Base sólida y control diario nuevo | T-01, T-02, T-04, HU-01, HU-07, HU-11 | 21 | Operador envía el control diario con obra y equipo automáticos |
| S2 | Sin conexión + primera vista de la administradora | HU-17, HU-18, HU-21, T-03 | 21 | Reporte en modo avión que llega solo; admin filtra y exporta |
| S3 | Preoperacional y evidencias | HU-08, HU-09, HU-19, HU-27 | 21 | Preoperacional sin señal con foto de un ítem en M; la foto llega al almacenamiento de evidencias y se ve en el panel; un freno en M deja la máquina No apta y la alerta aparece en el panel |
| S4 | Combustible y volquetas | HU-13, HU-15, HU-16, HU-14, HU-02, HU-03, HU-31 | 31 | Tanqueo de equipo menor con firma; viaje con solicitud de combustible atendida |
| S5 | Tablero y rendimiento | HU-22, HU-24, HU-29, HU-04, HU-05 | 26 | Tablero del día y tabla gal/h con datos del piloto; la administradora oculta un resumen y cambia el corte semanal |
| S6 | Cierre y salida a toda la flota | HU-23, HU-12, HU-06, HU-28, HU-30 | 17 | Admin crea un usuario, restablece una clave y reasigna un equipo; corrección auditada; novedad cerrada con orden de trabajo; capacitación del resto de la flota |
| S7 | Ítems configurables y cuentas de cobro | HU-32, HU-33, HU-34, HU-35, HU-36 | 29 | La administradora agrega un ítem y sale en el celular; reporte general de una obra y su cuenta de cobro |
| S8 | Firmas en obra y comprobantes | HU-37, HU-38, HU-39, HU-40, HU-41 | 28 | El representante firma en el celular y sale el Word de comprobantes de una obra |

El 16-dic-2026 Amilcar adelantó al S4 la gestión de usuarios y claves (HU-02, HU-03), porque el piloto necesita crear a los encargados de combustible y entregar claves, y el permiso de tanqueo nuevo (HU-31), que va en la misma ficha de la persona. S4 queda en 31 puntos, S5 en 26 y S6 en 17. Antes, S5 y S6 quedaban en 26 y 24 puntos, por encima de los 21 del resto. Si la velocidad real de S1 no alcanza, HU-30 es el primer recorte y pasa a una R1.1 después del 22 de enero.

**Releases**

- **R0.1 Piloto (fin de S2):** control diario sin conexión para 2 operadores de una obra; la administradora consulta y exporta.
- **R0.2 Campo completo (fin de S4):** los 4 formularios en uso por los 4 roles de la obra piloto.
- **R1.0 Flota completa (fin de S6):** panel y rendimiento; se capacita y se suma el resto de la flota.

**Ajustes al roadmap original**

- El modo sin conexión sube de la Fase 6 al MVP, porque es requisito de Nando.
- La app de campo pasa de React a Flutter (ADR-01); los formularios web hechos quedan como referencia y el panel sigue en React. El control diario de S1 se rehace en Flutter.
- Roles y permisos suben de la Fase 3 al MVP: el piloto ya necesita 4 roles.
- La Fase 2 crece de 3 a 6 sprints y absorbe el panel de la Fase 3; la hoja de vida pasa a la Fase 4 junto con mantenimiento.
- La telemetría sale de la Fase 6 como spike temprano (S-02): la reunión con Localizamos no bloquea nada y conviene tenerla pronto.

## 8. Preguntas, riesgos y gestión del cambio

No quedan preguntas abiertas para H&N. Falta definir la obra piloto (Q4): no bloquea S1, pero hace falta antes del piloto del 13 de noviembre.

**Respuestas confirmadas** (10 y 11 de octubre de 2026)

| # | Respuesta | Efecto en el plan |
| --- | --- | --- |
| 2 | Celulares propios, Android de gama baja o media; un iPhone es muy improbable | Android primero; app liviana, fotos comprimidas y borradas del celular al subir |
| 7 | Materiales: un registro por viaje | ADR-04 confirmado; HU-15 sin cambios |
| 9 | Siempre primero el preoperacional | HU-11 se habilita solo con el preoperacional del día enviado |
| 12 | Nando, dueño de H&N, administra el Microsoft 365 y da el acceso | Ya no aplica: el 16-dic-2026 se eligió Supabase Storage + NAS (ADR-03) |
| 3 | Hay un encargado de combustible por obra | HU-13: la obra se toma de la asignación del encargado, sin selector |
| 6 | Materiales: firma cualquier persona en obra. Control diario: firma la administradora, destinataria del formulario, cuando lo recibe. **Reemplazado el 22-dic-2026:** lo firman el operario y el representante de la obra (HU-37) | HU-15 desbloqueada: nombre en texto libre + firma. HU-11 desbloqueada: la app no pide receptor; la administradora firma en el panel y el reporte pasa de Pendiente de firma a Firmado |
| 1 | Formato vigente: FT-SST-001 v2 (oct-2026), uno por familia de equipo (VC, VL, EX, ML, CP); reemplaza al v1 y cubre los vehículos que usaban FT-CM-013. Firma el operador y da Vo.Bo. la administradora, que es la supervisora. No manejan turnos (a futuro, sin definir) | HU-08 y HU-09 desbloqueadas: la plantilla sale de la familia del equipo. Un preoperacional por equipo y día; campo turno opcional en el modelo. HU-28 nueva por el ciclo de novedades del v2 |
| 4 | Amilcar es Product Owner, Scrum Master y desarrollador; trabaja solo | S1 desbloqueado: Amilcar prioriza el backlog. Sigue abierta la obra piloto |
| 5 | Equipos menores: ranas (vibrocompactadoras), canguros (apisonadores) y trompos (mezcladoras). No aparecen en la codificación. Horómetro sin confirmar; se asume que no tienen | HU-05: el sistema les asigna código en el mismo formato (RAN-NN, CAN-NN, TRO-NN), aprobado; H&N los marca físicamente. Horómetro opcional, ya previsto en HU-05 y HU-13. Consumo de menores en galones por día, no por hora |
| 11 | Las alertas son las que reporta el preoperacional (Nando) | HU-09: NO APTO bloquea y alerta de inmediato; RESTR. alerta con plazo de 72 h. HU-28 alerta las novedades vencidas. Consumo fuera de rango (HU-25) y alertas por horómetro (E12) siguen fuera de Fase 1 |
| 13 | El líder de maquinaria y el supervisor son la misma administradora | HU-09 y HU-28: las alertas van solo a la administradora; no hace falta otro rol. HU-08: el Vo.Bo. lo da ella en el panel con su firma guardada; el operador ya no pide firma de supervisor en campo |
| 14 | Ranas, canguros y trompos no llevan preoperacional: son salidas de almacén | HU-08 solo para equipos mayores. Los menores siguen en el sistema por su consumo de combustible (tanqueos con código RAN, CAN, TRO) |
| 8 | Hoy no se tanquea siempre a tanque lleno; desde ahora el despacho se reglamenta por galones exactos | HU-24: consumo como promedio del periodo (galones / horas o km), no por tanqueo. HU-13: galones exactos obligatorios, con un decimal |
| 10 | Se arranca con los 8 resúmenes propuestos (R1–R8); a futuro se quitan o se agregan. La administradora elige cómo ver la semana | HU-29 y HU-30; tablas resumenes y preferencias\_tablero |

**Riesgos**

| Riesgo | Probabilidad | Mitigación |
| --- | --- | --- |
| Instalar y actualizar la app en los celulares de los operadores | Media | Android primero (confirmado); Play Store prueba interna o APK; pruebas en un Android de gama baja |
| Celulares propios de gama baja: poco espacio y datos móviles limitados | Alta | Fotos de menos de 500 KB, borradas al subir; la base local solo guarda asignación, catálogos y lo pendiente; al cerrar sesión se borran los datos locales |
| Reportes que llegan tarde chocan entre sí | Alta | Se guardan como "a revisar", nunca se rechazan |
| Los operadores no adoptan la app | Media | Pantallas de un solo paso, piloto pequeño, capacitación en obra |
| Los Vo.Bo. diarios se acumulan en el panel sin darse | Media | Vo.Bo. en lote con la firma guardada; el tablero muestra los pendientes y pone primero los RESTR.; el campo no espera ninguna firma |
| Se pierden fotos por un borrado o por perder el proyecto de Supabase | Baja | Respaldo nocturno del bucket y de la base al NAS de la oficina (ADR-03) |
| Vence el secreto de la app y las fotos dejan de subir | Baja | Certificado en vez de secreto o recordatorio de renovación; el celular conserva las fotos hasta que suban |
| Cambios frecuentes de requisitos | Alta | Proceso de cambio (abajo) |
| Capacidad de un solo desarrollador | Alta | Recalibrar la velocidad tras S1 y recortar por MoSCoW, no por calidad |

**Cómo entran los cambios del cliente**

1. Toda petición nueva se anota en ClickUp como historia en el backlog, no se programa en el momento.
2. En el refinamiento semanal se estima y la PO la prioriza frente a lo existente.
3. El sprint en curso no cambia, salvo un bloqueo de operación; si entra algo, sale algo de igual tamaño.
4. Cada review termina con una lista corta de ajustes acordados, enviada por escrito a la PO y a Nando.
5. Este documento y el de contexto se actualizan al cierre de cada sprint.
