# App de campo

Flutter, Android primero. Sin conexión: escribe en SQLite (drift) y una cola envía a Supabase cuando hay señal.
Contexto del proyecto: [`../../CLAUDE.md`](../../CLAUDE.md). Modelo de datos: [`../../docs/modelo-datos.md`](../../docs/modelo-datos.md).

## Correr en local

```bash
flutter pub get
# Contra el proyecto dev (lo normal): los valores públicos ya están en el archivo
flutter run --release --flavor dev --dart-define-from-file=dart_defines.dev.json
# Contra prod (solo para probar el APK de prod; ver la regla de entornos en el README raíz)
flutter run --release --flavor prod --dart-define-from-file=dart_defines.prod.json
# Contra el Supabase local de Docker
flutter run --flavor dev \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<PUBLISHABLE_KEY de `supabase start`> \
  --dart-define=DOMINIO_USUARIOS=hyn.local
```

Esos valores quedan **dentro del APK**: una vez compilado no hace falta pasar nada al instalarlo. Cada APK apunta a un solo proyecto.

Sin esos `--dart-define`, `Supabase.initialize` falla (`Config.configurado` queda en `false`).

## Sabores y firma

| Sabor | Paquete | Nombre visible | Apunta a |
|---|---|---|---|
| `dev` | `co.hyn.campo.dev` | H&N Campo DEV | Supabase dev |
| `prod` | `co.hyn.campo` | H&N Campo | Supabase prod |

Conviven en el mismo celular. Cada entrega nueva sube el número tras el `+` de `version` en `pubspec.yaml`: Android no instala una versión con un número menor o igual.

**Firma.** Se usa una sola clave, y **si se pierde, los celulares no pueden actualizar**: habría que desinstalar la app en cada uno, con lo que se perderían los reportes sin enviar. Guárdela fuera del repo, con una copia de respaldo aparte junto con su contraseña.

```bash
# Una sola vez. Pide la contraseña: no la escriba en el comando.
keytool -genkeypair -v -keystore ~/hyn-campo.jks -alias campo -keyalg RSA -keysize 2048 -validity 10000
```

`android/key.properties` (fuera de Git):

```properties
storeFile=/home/<usuario>/hyn-campo.jks
storePassword=...
keyAlias=campo
keyPassword=...
```

Secretos del repo para el CI: `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

```bash
base64 -w0 ~/hyn-campo.jks | gh secret set ANDROID_KEYSTORE_B64
gh secret set ANDROID_KEYSTORE_PASSWORD   # pide el valor
gh secret set ANDROID_KEY_ALIAS --body campo
gh secret set ANDROID_KEY_PASSWORD        # pide el valor
```

Con los secretos, cada push a `main` que toque la app publica los artefactos `campo-apk-dev` y `campo-apk-prod`. Sin ellos, el APK de dev sale con la clave de depuración y el job falla al llegar a prod. Guía para instalar: [`../../docs/instalar-app.md`](../../docs/instalar-app.md).

**Google Play.** La app de prod se reparte por la prueba interna de Play: el workflow `publicar-play.yml` sube el AAB cuando sube la `version` de `pubspec.yaml` en `main`. Pasos y secreto `PLAY_SERVICE_ACCOUNT_JSON`: [`../../docs/publicar-play.md`](../../docs/publicar-play.md).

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
