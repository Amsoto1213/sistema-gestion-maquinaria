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

## 4. Solo tema claro (panel y app)

No hay modo oscuro ni selector de tema (decisión de Amilcar, 22-dic-2026). El
panel y la app se ven claros aunque el computador o el celular estén en oscuro.
No agregue clases `dark:` en el panel ni `darkTheme` en la app.

## 5. Colores de H&N (panel, app y página web)

Salen del logo: azul marino `#12223A` y naranja `#E3843A` → `#C25A28`. Están en
`apps/panel/src/index.css`, `apps/campo/lib/core/tema/tema.dart` y
`sitio/estilos.css`; si uno cambia, cambian los tres.

- **Marino:** encabezado, barra superior y botón principal, siempre con texto
  blanco.
- **Naranja:** solo adorno de marca (símbolo, franja, sección activa). Nunca en
  botones, avisos ni estados: el ámbar ya dice "restringido / a revisar" y el
  rojo "no apto", y se confundirían.
- **Botones de firma en la app:** `BotonFirma` (`core/adjuntos/boton_firma.dart`).
  Sin firmar va lleno en marino y ya firmado con borde verde. Nunca pálido ni
  solo con borde: en el celular se ve apagado (Amilcar, 22-dic-2026).
- **Clases `indigo-*` del panel:** la escala está reemplazada por azules de la
  marca. Use `bg-indigo-600` para el botón principal y `text-indigo-700` para
  enlaces; salen con los colores de H&N.
- **Logo:** solo el símbolo con el texto "H&N". El logo completo que hay dice
  "CONTRUCTORES", sin la S; no usarlo hasta tener uno corregido.

## 6. Lo que abre algo se ilumina y se abre con un clic (solo panel)

Pedido de Amilcar, 22-dic-2026.

- **Un clic en cualquier parte de la fila abre su detalle.** Use `FilaClic`
  (`apps/panel/src/features/marco/Fila.tsx`). Los botones, enlaces y casillas de
  la fila siguen haciendo lo suyo, y seleccionar texto para copiarlo no la abre.
- **Solo se ilumina lo que abre algo.** Una fila sin detalle no cambia al pasar
  el mouse: si se ilumina, tiene que responder al clic.
- **El clic nunca guarda, borra ni desactiva.** Abre el detalle o el formulario;
  la acción lleva su propio botón.
- **Con un formulario abierto, el clic en la fila no lo cierra** si se perdería lo
  escrito: se cierra con Cancelar o con el botón que lo abrió.
- **Siempre queda un botón o enlace dentro de la fila** (el `+` de
  `BotonDetalle`, el código, el número) para quien usa el teclado.
- **Los botones cambian de color al pasar el mouse**, y los deshabilitados no
  (`not-disabled:hover:…`).

## 7. Las listas se abren al lado del campo (solo panel)

Pedido de Amilcar, 23-dic-2026: al abrir una lista se escogía una opción sola y
había que darle justo en la flecha.

- **Use `Lista`** (`apps/panel/src/features/marco/Lista.tsx`), nunca `<select>`.
  Se escribe igual y sirve con `register`.
- **Un clic en cualquier parte del campo la abre**, debajo o encima, sin taparlo.
- **Nada se escoge hasta tocar una opción.** Un clic por fuera o Esc la cierran y
  queda lo que había.
- Con el teclado: Espacio o flechas para abrir, letras para saltar (`EXC-1…`) y
  Enter para escoger.

## 8. Ningún error sale crudo (solo panel)

Pedido de Amilcar, 23-dic-2026: una pantalla falló y solo se vio el error del
navegador, en inglés.

- **Una pantalla que falla muestra `PantallaError`**, con qué hacer y el menú a la
  mano. Las rutas nuevas van dentro del grupo que ya la tiene en `App.tsx`.
- **Los errores de consultas y cambios se traducen solos** (`lib/errores.ts`,
  conectado en `main.tsx`). En un `try/catch` propio use `mensajeClaro(e)`.
- **El detalle técnico queda aparte**, en "Detalle para soporte" y en la consola.
