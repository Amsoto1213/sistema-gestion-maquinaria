# Publicar H&N Campo en Google Play

La app de prod (`co.hyn.campo`, Supabase prod) se reparte por la **pista de prueba interna** de Google Play: no queda pública, no pasa por la revisión larga de Google, los operadores la instalan desde la Play Store con un enlace y se actualiza sola. Admite hasta 100 testers.

El CI (`.github/workflows/publicar-play.yml`) compila el AAB firmado y lo sube a Play cada vez que sube la `version` de `apps/campo/pubspec.yaml` en `main`. También se corre a mano desde **Actions → Publicar en Google Play → Run workflow**.

## Una sola vez

### 1. Cuenta de desarrollador (USD 25, un solo pago)

En <https://play.google.com/console/signup>.

- **Cuenta de organización a nombre de H&N** (recomendada): la app queda de la empresa. Pide el número D-U-N-S de H&N (gratis, puede tardar varios días si no lo tienen) y verificar la empresa.
- **Cuenta personal**: más rápida, pero la app queda a nombre de quien la cree. Se puede transferir después.

Google verifica la identidad; puede tardar unos días.

### 2. Crear la app

**Crear app** → nombre `H&N Campo`, idioma predeterminado **Español (Latinoamérica) – es-419**, App, Gratis.

En **Configuración → Integridad de la app → Firma de apps** deje que **Google administre la clave de firma** (opción por defecto). La clave que ya está en los secretos `ANDROID_*` pasa a ser la **clave de subida**: con ella firma el CI y Google vuelve a firmar para los celulares. Si se pierde, Google permite cambiarla.

Play Console pide llenar algunos formularios de **Contenido de la app** (política de privacidad, seguridad de los datos, clasificación de contenido, público objetivo). Respóndalos: la app guarda usuario, fotos de evidencia y reportes de trabajo, todo en Supabase. La política de privacidad está en `sitio/privacidad.html` (ver `sitio/README.md`).

### 3. Cuenta de servicio para el CI

1. En <https://console.cloud.google.com> cree (o elija) un proyecto y active la **Google Play Android Developer API**.
2. **IAM → Cuentas de servicio → Crear**. Nombre: `ci-play`. Sin roles.
3. En la cuenta creada: **Claves → Agregar clave → JSON**. Se descarga un archivo.
4. En Play Console: **Usuarios y permisos → Invitar usuarios** → el correo de la cuenta de servicio (`ci-play@…iam.gserviceaccount.com`) → **Permisos de la app: H&N Campo** → marque **Publicar en pistas de prueba** (y ver información de la app).
5. Guarde el JSON como secreto del repo y borre el archivo:

```bash
gh secret set PLAY_SERVICE_ACCOUNT_JSON < ~/Descargas/ci-play-xxxx.json
rm ~/Descargas/ci-play-xxxx.json
```

Sin ese secreto el workflow avisa y no sube nada.

### 4. Primera versión

Google no deja publicar por la API una app que nunca ha tenido versión. La primera vez:

1. **Actions → Publicar en Google Play → Run workflow** con estado `draft`.
2. En Play Console: **Pruebas → Prueba interna** → abra el borrador → **Revisar versión → Lanzar**.

Si Play rechaza la subida, descargue el AAB del artefacto `campo-aab-prod-<versión>` de esa ejecución y súbalo a mano en **Prueba interna → Crear versión**.

### 5. Testers

**Pruebas → Prueba interna → Testers** → cree una lista con el **correo de Google (Gmail) que tiene cada celular**. Copie el **enlace para unirse** y mándelo por WhatsApp.

En el celular: abrir el enlace con la cuenta de Google del celular → **Aceptar** → **Descargar en Google Play** → **Instalar**. Desde ahí la Play Store la actualiza sola.

## Cada versión nueva

1. Suba el número de `version` en `apps/campo/pubspec.yaml`, sobre todo el que va tras el `+` (Play rechaza un número repetido o menor).
2. Opcional: cambie el texto de novedades en `apps/campo/distribution/whatsnew/whatsnew-es-419` (máx. 500 caracteres).
3. Fusione a `main`. El workflow compila, sube a la prueba interna y los celulares se actualizan solos.

## Ojo con los APK instalados a mano

Un celular que ya tenga **H&N Campo** (prod) instalado desde un APK no se actualiza por Play: la firma y el número de versión no coinciden. Antes de pasarlo a Play, **verifique que no tenga reportes sin enviar**, desinstale la app y luego instálela desde el enlace. La app DEV (`co.hyn.campo.dev`) no se toca: es otra app.
