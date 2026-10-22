# App de campo

Flutter, Android primero. Sin conexión: escribe en SQLite (drift) y una cola envía a Supabase cuando hay señal.
Contexto del proyecto: [`../../CLAUDE.md`](../../CLAUDE.md). Modelo de datos: [`../../docs/modelo-datos.md`](../../docs/modelo-datos.md).

## Correr en local

```bash
flutter pub get
# Contra el proyecto dev (lo normal): los valores públicos ya están en el archivo
flutter run --release --dart-define-from-file=dart_defines.dev.json
# Contra prod (solo para probar el APK de prod; ver la regla de entornos en el README raíz)
flutter run --release --dart-define-from-file=dart_defines.prod.json
# Contra el Supabase local de Docker
flutter run \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<PUBLISHABLE_KEY de `supabase start`> \
  --dart-define=DOMINIO_USUARIOS=hyn.local
```

Esos valores quedan **dentro del APK**: una vez compilado no hace falta pasar nada al instalarlo. Cada APK apunta a un solo proyecto.

Sin esos `--dart-define`, `Supabase.initialize` falla (`Config.configurado` queda en `false`).

## Piso de Android

`android/app/build.gradle.kts` deja `minSdk = flutter.minSdkVersion` (no un número fijo) a propósito:
con Flutter 3.47.7 resuelve a **24 (Android 7.0)**. Confirmado con
`aapt dump badging build/app/outputs/flutter-apk/app-release.apk`, que mostró
`sdkVersion:'24'` aunque el código pedía un `minSdk` más bajo — `flutter build`
revierte cualquier valor menor escrito a mano, así que no vale la pena fijarlo.

Si alguna vez hace falta bajar el piso (un operador con Android 6, por ejemplo),
hay que revisar si una versión de Flutter más vieja lo permite y si los plugins
nativos en uso (`sqlite3_flutter_libs`, `workmanager`) lo soportan: `workmanager_android`
ya exige mínimo 23. H&N confirmó (oct 2026) que ningún celular de la flota está por
debajo de Android 7.0.

## Generar el código de drift

Tras tocar una tabla en `lib/core/db/`:

```bash
dart run build_runner build
```

## Pruebas

```bash
flutter analyze
flutter test
```

## Estructura

```
lib/
  core/
    config/      valores por --dart-define (URL, clave, dominio de usuarios)
    supabase/     cliente e inicio de sesión (correo sintético usuario@dominio)
    db/           drift: cola_salida, cache_datos_campo
    cola/         encolar y vaciar la cola de salida
    providers.dart
  features/
    login/
    inicio/        pantalla de prueba de T-04; HU-11 la reemplaza por el control diario
```
