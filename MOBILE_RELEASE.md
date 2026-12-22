# Autopilot — publicar la app nativa (iPhone y Mac)

> **La app actual es nativa** (SwiftUI, en `native/`). El resto del documento, desde «Datos de la app», describe el envoltorio Capacitor antiguo y se conserva solo como referencia (sobre todo el análisis de pagos y reader apps). Para publicar, usa esta parte.

## Lo que ya está preparado en el repo

- **Bundle IDs**: `app.autopilotplan` (iPhone), `app.autopilotplan.widgets` (Live Activity) y `app.autopilotplan.mac` (Mac).
- **Firma automática**: `DEVELOPMENT_TEAM: 3245AGM98R` en `native/project.yml` (cámbialo por tu Team si usas otro).
- **Capacidades**: HealthKit, App Group `group.app.autopilotplan` (la miniatura del ejercicio se comparte con la Live Activity) y Live Activities (`NSSupportsLiveActivities`).
- **Privacidad**: textos de cámara, fotos y Salud; `PrivacyInfo.xcprivacy` en la app y en la extensión de widgets; `ITSAppUsesNonExemptEncryption = NO` (HTTPS y nada más); solo vertical en el iPhone.
- **Versión**: `1.0` (build `1`) en `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`.

## Requisitos

- Apple Developer Program (99 USD/año) y Xcode actualizado.

## Probar antes de firmar

```bash
cd native
xcodegen    # regenera el proyecto tras tocar project.yml
xcodebuild -scheme Autopilot -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

Los tests de interfaz (`native/AutopilotUITests`) arrancan Inicio con datos de muestra (`-previewHome`) y comprueban la tarjeta del día, el deslizamiento entre días y la tira de la semana.

## Firmar y subir (TestFlight)

1. Abre `native/Autopilot.xcodeproj` → target **Autopilot** → Signing & Capabilities → elige tu **Team**. Xcode registra el App ID, el App Group y HealthKit.
2. Destino **Any iOS Device (arm64)** → **Product → Archive**.
3. Organizer → **Distribute App → App Store Connect → Upload**.
4. En App Store Connect: **TestFlight** → espera el procesado → el cuestionario de cifrado ya viene contestado por `ITSAppUsesNonExemptEncryption` → añade testers.

## Ficha en App Store Connect

- Nombre, subtítulo, descripción y palabras clave: `store-assets/STORE_LISTING_ES.md`.
- Capturas reales de la app: `store-assets/app-store/`.
- Categoría **Salud y forma física**; privacidad https://autopilotplan.com/legal/privacidad y soporte https://autopilotplan.com.
- **App Privacy**: debe coincidir con `native/Autopilot/PrivacyInfo.xcprivacy` (correo, nombre, ID de usuario, salud/fitness, fotos y otro contenido; sin tracking).
- **Eliminación de cuenta**: Ajustes → Eliminar cuenta.
- **Cuenta de prueba** para el revisor y sus notas.
- Antes de enseñar precios o enlaces de compra dentro de la app, revisa el análisis de pagos de más abajo (§7–9).

## Mac (opcional)

El mismo proyecto compila para macOS (`app.autopilotplan.mac`). Se distribuye aparte (Mac App Store o directo, con notarización si va fuera de la tienda).

---

## Documento antiguo (envoltorio Capacitor)

El proyecto `ios/` y `android/` ya existen en el repo y la configuración de
Capacitor está hecha. **No ejecutes `cap init` ni `cap add`.**

## Datos de la app

- **Nombre:** Autopilot
- **Bundle ID:** `app.lovable.aa0029da00154c05a2b503e61df0f87c`
- **Esquema de enlaces propios (deep links):** `autopilot://`
- **Retorno de autenticación nativa:** `autopilot://auth-callback`
- **Privacidad:** https://autopilotplan.com/legal/privacidad
- **Términos:** https://autopilotplan.com/legal/terminos
- **Soporte:** https://autopilotplan.com (chat dentro de la app)

## Requisitos

- Mac con **Xcode** actualizado + cuenta **Apple Developer Program** (99 USD/año).
- Node 20+.

---

## 1. Instalar dependencias

```bash
git pull
npm install
```

## 2. Build de producción + sync solo iOS

`capacitor.config.ts` solo añade `server.url` (hot-reload) cuando
`CAP_DEV=1`. Para la tienda **siempre** `CAP_DEV=0`, así la app carga el
bundle local de `dist/`.

```bash
npm run ios:sync     # CAP_DEV=0 → vite build + cap sync ios
```

Comprobación rápida de que no hay hot-reload en el binario (no debe imprimir
ninguna línea `url`):

```bash
grep -n "url" ios/App/App/capacitor.config.json
```

Solo para desarrollo contra Lovable (nunca para subir a la tienda):

```bash
npm run ios:dev      # CAP_DEV=1 cap sync ios
```

Iconos y splash (si cambias `resources/`):

```bash
npm run assets:generate && npm run ios:sync
```

## 3. Abrir Xcode

```bash
npm run ios:open     # equivale a CAP_DEV=0 npx cap open ios
```

## 4. Configurar firma

En Xcode, target **App** → **Signing & Capabilities**:

1. **Automatically manage signing** activado y selecciona tu **Team**.
2. **Bundle Identifier** = `app.lovable.aa0029da00154c05a2b503e61df0f87c`.
3. Añade la capability **Sign In with Apple** (obligatoria para el botón
   "Continuar con Apple").
4. `Info.plist` ya incluye el esquema `autopilot`, los textos de cámara/fotos
   y `ITSAppUsesNonExemptEncryption = false`.
5. Sube **Version** (`1.0.0`) y **Build** (`1`).

## 5. Probar en un iPhone real

```bash
npm run ios:sync
npm run ios:open
```

En Xcode elige tu iPhone conectado y pulsa **Run**. Prueba en el dispositivo:

- Registro con correo → abrir el enlace del email → debe abrir **la app**
  (probar con la app abierta y con la app cerrada).
- "¿Olvidaste tu contraseña?" → enlace del email → pantalla de nueva contraseña.
- **Continuar con Apple** → hoja de Apple → vuelve a la app con sesión activa.
- Cerrar y reabrir la app: la sesión debe mantenerse.
- Chat con el teclado abierto, subida de fotos (cámara y galería).
- Eliminar cuenta desde Ajustes.
- Girar el teléfono (horizontal) y probar en iPad.

## 6. Subir a TestFlight

En Xcode:

1. Destino **Any iOS Device (arm64)**.
2. **Product → Archive**.
3. En el Organizer: **Distribute App → App Store Connect → Upload**.

En https://appstoreconnect.apple.com:

4. **TestFlight** → espera el procesado → responde el cuestionario de
   exportación de cifrado → añade testers internos.
5. Instala TestFlight en tu iPhone y repite las pruebas del punto 5.

## 7. Enviar a revisión

1. Crea la ficha en App Store Connect: nombre, subtítulo, descripción,
   palabras clave, categoría **Salud y forma física**.
2. Capturas reales de las tres pantallas (ver `store-assets/app-store/README.md`).
3. URL de privacidad y de soporte (arriba).
4. **App Privacy**: declara los datos que recoges (correo, nombre, datos de
   salud/actividad, fotos, historial de compras, identificadores) y su uso.
   Debe coincidir con `ios/App/App/PrivacyInfo.xcprivacy`.
5. **Account deletion**: indica que se borra desde Ajustes → Eliminar cuenta
   y que eso cancela la suscripción en Stripe.
6. Cuenta de prueba para el revisor (correo + contraseña) en *App Review
   Information*, con las notas de `store-assets/STORE_LISTING_ES.md`.
7. **Compras**: esta versión no vende nada dentro de la app (ver sección 9).
   No puede haber precios, CTAs de compra ni enlaces a checkout.
8. **Submit for Review**.

---

## 8. Configuración externa pendiente (fuera de Lovable)

| Dónde | Qué falta |
|---|---|
| Backend → Auth → URL Configuration | Añadir a *Redirect URLs*: `autopilot://auth-callback` y `autopilot://auth-callback?**`. Sin esto los enlaces de email y Apple no vuelven a la app. |
| Backend → Auth → Sign In Methods → Apple | Activar Apple. Para publicar con tu propia marca hace falta *bring your own credentials*: **Team ID**, **Key ID**, **Services ID (Client ID)** y el **.p8** de Apple Developer. Yo no puedo generarlos. |
| Apple Developer → Identifiers | Activar **Sign In with Apple** en el App ID y crear el **Services ID** con el dominio `autopilotplan.com` y la callback de Supabase `https://<ref>.supabase.co/auth/v1/callback`. |
| App Store Connect | Ficha, capturas, App Privacy, cuenta de prueba. |
| Xcode → Signing & Capabilities | El target declara `DEVELOPMENT_TEAM = 3245AGM98R` y el proyecto `M45M4ZHZR4`. Deja **un único team** (el tuyo) en ambos sitios o la subida falla. No hay `.entitlements`: créalo solo si añades capabilities. |
| Bundle ID | `app.lovable.aa0029da00154c05a2b503e61df0f87c` es de Lovable. Regístralo en tu cuenta (o cámbialo en `capacitor.config.ts` + `Info.plist` + App Store Connect) antes de archivar. |
| Google Calendar | La conexión de calendario vuelve a la web (`autopilotplan.com`). Si la quieres dentro de la app hay que añadir el retorno nativo al OAuth de Google. |

## 9. Pagos en iOS v1 — sin venta de bienes digitales

La v1 iOS **no integra StoreKit ni IAP**, y **tampoco se acoge a §3.1.3(a)
(reader apps)**. Esa guideline enumera solo revistas, periódicos, libros,
audio, música y vídeo: una app de entrenamiento y nutrición no entra en la
lista, y §3.1.3(b) exigiría además ofrecer lo mismo por IAP.

El modelo real de la v1 es: **app gratuita sin ningún punto de venta digital**.

- En iOS no se muestran precios, botones de compra, comparativas de planes ni
  guías en PDF de pago (App Store §3.1.1). El filtro vive en
  `src/pages/Recursos.tsx` y `src/components/BookPreviewModal.tsx`.
- Los puntos donde la web muestra upsell se sustituyen por copy neutro, sin
  dominio ni llamada a la acción: *"Esta función forma parte de los planes de
  pago."* (`IosFeatureLocked.tsx`).
- Los usuarios que ya pagaron en web conservan su acceso porque el
  `subscription_tier` vive en Supabase, no en la tienda.
- La gestión de suscripción (`customer-portal`) se abre siempre con
  `Browser.open` del plugin `@capacitor/browser` cuando hay app nativa, nunca
  con `window.open` ni dentro del WebView. Se oculta el *precio* del plan, pero
  no la posibilidad de cancelar: borrar la cuenta cancela la suscripción en
  Stripe (`supabase/functions/delete-account`).
- Precios reales: **Plus 14,99 €/mes** y **Coach 49 €/mes**
  (`src/config/tiers.ts`). Cualquier texto con otra cifra está desactualizado.

### Por qué no "reader app"

| Requisito de §3.1.3(a) | Autopilot |
|---|---|
| Categoría: revistas, periódicos, libros, audio, música o vídeo | ❌ Fitness y nutrición |
| §3.1.3(b): mismo contenido disponible por IAP | ❌ No hay IAP |
| Sin enlaces de compra fuera de la app | ✅ (tras estos cambios) |

Presentarse como reader app es un rechazo garantizado. Si en el futuro se
quiere vender en iOS, el camino es StoreKit 2:

1. Crear suscripciones auto-renovables en App Store Connect.
2. Integrar un plugin IAP nativo y mostrar precios Apple **solo en iOS**.
3. Añadir "Restaurar compras" en Ajustes (requisito Apple).
4. Validar recibos vía función de backend y Server-to-Server Notifications.
5. Mantener Stripe solo para la web y sincronizar `entitlements`.

---

## 10. Android (Play Store)

```bash
npm run mobile:sync
```

Keystore (una vez):

```bash
keytool -genkeypair -v -keystore android/autopilot-release.jks \
  -alias autopilot -keyalg RSA -keysize 2048 -validity 10000
```

Copia `android/keystore.properties.example` → `android/keystore.properties`,
rellena contraseñas y genera el AAB:

```bash
npm run android:aab
```

Salida: `android/app/build/outputs/bundle/release/app-release.aab`.

> Para Android falta además declarar el esquema `autopilot://` en
> `android/app/src/main/AndroidManifest.xml` (en iOS ya está hecho).

## 11. Actualizaciones futuras

```bash
git pull && npm install
npm run ios:sync
npm run ios:open   # sube Version/Build → Archive → Upload
```
