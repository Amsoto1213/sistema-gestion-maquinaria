# Cómo arrancar cada sprint con Claude Code

Un chat nuevo por sprint. Claude Code lee `CLAUDE.md` solo; el resto hay que pedírselo.

## Antes del chat

1. Crear `docs/sprints/S<n>.md` con objetivo, ítems, orden y decisiones (copiar la estructura de `S1.md`).
2. Si el backlog cambió, volver a exportar el documento de Fase 1 a `docs/fase1-backlog.md`.

## Primer mensaje (copiar y ajustar)

```
Arrancamos el Sprint <n>. Lee CLAUDE.md, docs/sprints/S<n>.md, docs/modelo-datos.md
y los criterios de aceptación de <ítems> en docs/fase1-backlog.md.

Antes de escribir código:
1. Dime qué entendiste del objetivo y la demo de la review.
2. Propón el plan por historia: archivos que vas a crear o tocar, migraciones nuevas
   (si hacen falta) y cómo lo vas a probar.
3. Señala cualquier criterio ambiguo o que choque con el modelo de datos.

Trabajamos una historia a la vez, en su propia rama, y no pasamos a la siguiente
hasta que cumpla la Definition of Done.
```

## Al cerrar el sprint

```
Cerramos el Sprint <n>. Revisa lo hecho contra docs/sprints/S<n>.md y la Definition of Done:
qué quedó terminado, qué no y por qué. Actualiza docs/modelo-datos.md si cambió el esquema
y escribe las notas de la review en docs/sprints/S<n>-review.md.
```
