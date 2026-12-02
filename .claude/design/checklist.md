# Checklist antes de publicar una versión

Pásala en cada pantalla nueva o cambiada. Si algo falla, no se publica.

## Identidad

- [ ] Fondo carbón/negro (`#0B0A0A` / `#000000`) o blanco puro en modo claro; un único dorado de marca (`#D8B25E`) y una acción dorada por pantalla.
- [ ] Tarjetas con borde translúcido del 6 % (nunca contorno tosco) y radios del sistema (22 / 28 px); botones y campos en píldora.
- [ ] Lo primero que se lee es una cifra grande, una foto real o un titular redondeado.
- [ ] Fotos reales o de marca; ninguna ilustración, emoji ni icono suelto como protagonista.
- [ ] Usa los componentes comunes (`EmptyState`, `ListGroup`, `PageHero`, `PublicLayout`, piezas de acceso…) en vez de copias.
- [ ] Textos con clases `type-*`; ningún `text-xs`/`text-sm`/`text-[Npx]` para interfaz.
- [ ] Cifras protagonistas en Big Shoulders 800 y `tabular-nums`; formato español (`49,6`, `2.366`).

## Plataformas

- [ ] Revisada a 375–393 px (iPhone) y a 1280 px (Mac/escritorio).
- [ ] Sin scroll horizontal; nada aplastado en columnas flex (`shrink-0` en cabeceras).
- [ ] Funciona igual en la app de iPhone, la de Mac (`isMacApp`) y el APK de Android.

## Accesibilidad

- [ ] Zonas táctiles ≥ 44 pt y etiquetas en los botones de solo icono.
- [ ] Con letra al 140 % (`--type-scale: 1.4`) nada se corta ni se monta.
- [ ] Con «reducir movimiento» todo se ve quieto y completo.
- [ ] VoiceOver lee todo el contenido (las escenas animadas tienen su lista `sr-only`).

## Verdad

- [ ] Ninguna cifra, testimonio ni función inventada.
- [ ] Lo de pago dice su plan y respeta los planes ocultos en Admin (`usePlanAvailability`).

## Email

- [ ] Fondo `#0B0A0A`, contenedor centrado de 560 px y esquinas de 28 px.
- [ ] Marca centrada, texto Inter legible y CTA píldora `#D8B25E` con texto oscuro.
- [ ] OTP y métricas en Big Shoulders; todas las plantillas reutilizan `email-styles.ts`.

## Publicar

- [ ] `npx vitest run` y `npx tsc --noEmit -p tsconfig.app.json` en verde.
- [ ] Push a `main` (genera el APK de Android y la web) y publicar en Lovable.
- [ ] Reinstalar en iPhone y Mac.

## Test sin logo

- [ ] Si tapo el logo y la palabra «Autopilot», ¿se sigue sabiendo que es Autopilot? (el AP, cifras en `.type-figure`, dorado, tratamiento de foto)
- [ ] La carga usa `Spinner` o `BrandLoader`, nunca aspas ni `ProgressView`.
- [ ] Solo un `BrandMark` por vista, y nunca como relleno.
- [ ] Ningún dorado fuera del token (`--primary` / `Palette.gold`).
