# Guía de UI del panel y la app

Reglas de interfaz que valen para toda pantalla nueva. Si una pantalla necesita
romper una, se discute antes y se anota aquí la excepción.

## 1. Los botones no cambian de lugar

Un botón que hace lo mismo queda siempre en el mismo sitio, sin importar qué
filtros, tipo de reporte o mensajes estén a la vista. La persona aprende dónde
está y lo toca sin buscarlo.

- **Acciones en un bloque fijo.** Las acciones de una barra (Limpiar, Exportar,
  Dar Vo.Bo., Guardar…) van juntas en un contenedor propio a la derecha
  (`shrink-0`), fuera de la zona que crece o hace salto de línea.
- **Lo que aparece y desaparece va al final.** Un filtro o campo que depende de
  otro (p. ej. Vo.Bo., solo en el preoperacional) se pone al final de su grupo,
  nunca antes de un botón ni de campos que siempre están.
- **Ancho fijo si el texto cambia.** Un botón cuyo texto cambia (Exportar a
  Excel → Exportando…, Dar Vo.Bo. (3)) lleva ancho fijo o mínimo (`w-40`) para
  no empujar a sus vecinos.
- **Los mensajes no empujan.** Errores y confirmaciones van debajo, en su propia
  línea (`w-full` o un bloque aparte), no al lado de un botón.
- **Mismo orden en pantallas parecidas.** Si dos vistas comparten acciones,
  van en el mismo orden y el mismo lado. En las barras de filtros: Limpiar a la
  izquierda, la acción principal (Exportar) a la derecha.

## 2. Filtros sin botón de Filtrar

Los filtros se aplican solos al cambiar un valor (con una pausa corta, ~400 ms,
para no consultar mientras se escribe una fecha). Los filtros viajan en la URL
para que atrás/adelante del navegador y los enlaces compartidos funcionen; ver
`apps/panel/src/features/reportes/filtros.ts` y `ReportesPage.tsx`.

## 3. Siempre decir quién

Todo registro de campo que se muestra en el panel (novedad, reporte, viaje,
tanqueo) dice quién lo hizo, no solo el equipo.

## 4. Modo oscuro (panel)

El encabezado tiene un selector de tema (automático, claro, oscuro); la elección
queda guardada en el navegador y "automático" sigue al computador. No se usan
clases `dark:` en las pantallas: `apps/panel/src/features/tema/tema-oscuro.css`
traduce cada clase de color a su versión oscura. Si una pantalla nueva usa una
clase de color que no está allí, `tema.test.ts` falla: agréguela al archivo (o a
su lista `sin-cambio` si ya se lee bien sobre fondo oscuro). Las insignias de
estado (APTO, RESTR., NO APTO, Varado…) conservan su color en los dos temas, y
firmas y recuadro de firma siguen en blanco.
