# Firma de marca: el monograma AP

Objetivo: Autopilot se reconoce **sin logo**. Si tapas la marca en una pantalla, tarjeta, vídeo, email, notificación o post, se tiene que seguir sabiendo que es Autopilot.

## Las piezas

| Pieza | Regla | Dónde vive |
|---|---|---|
| **Símbolo** | Desde el 12-11-2026, el monograma AP dorado (la propuesta de ChatGPT): la pata derecha de la «A» hace de palo de la «P». Geometría única: `BRAND_A` y `BRAND_P` (caja `BRAND_VIEWBOX`, 916 × 500); `size` es el ancho. Es la marca de agua, el loader y el logo pequeño (barras laterales, cabecera web, cabecera de Hoy). **Una sola por vista.** | `BrandMark` (`src/shared/components/ui/brand-mark.tsx`, `native/Autopilot/Design/Components.swift`) |
| **Icono** | El cuadro en el dorado de la marca con luz arriba y el AP en negro, levantado con una sombra corta; sin brillos ni bisel. Mismo icono en iPhone, Mac, web, PWA, Android y el splash. En acceso, registro, bienvenida, «¿Quién entrena?» y el arranque se pinta el icono, no el AP suelto. | `scripts/gen-icon.mjs` (único origen; PNG de la web a 256 colores), `AppIconMark` (`src/shared/components/ui/app-icon-mark.tsx`, `Components.swift`) |
| **Carga** | Siempre el AP con la «P» latiendo, nunca las aspas de iOS ni `ProgressView`. Dentro de un botón dorado, en el color de su texto (`text-primary-foreground` / `BrandLoader(color: Palette.background)`; `.tint` no lo cambia). | `Spinner` (web), `BrandLoader` (nativo) |
| **Cifras** | Las cifras protagonistas (kg, %, récords, kcal) van en Big Shoulders 800 y `tabular-nums`. El resto del texto sigue en Inter. | `.type-figure`, `font-figure` / `Font.figure(size:)` |
| **Movimiento** | `cubic-bezier(.34,1.56,.64,1)` durante 360 ms (`--ease-brand`, `--dur-brand`), con un ligero rebote de muelle. | `src/index.css` |
| **Háptica** | Fuerte, suave, fuerte (2-1-2, la cadencia de una repetición) **solo** al cerrar una serie. | `hapticSignature()`, `Haptics.signature()` |
| **Foto y vídeo** | Gradación ámbar cálida, negros profundos, saturación ≈85 %, grano fino y fundido a negro en el tercio inferior. | Prompt de `supabase/functions/exercise-video` |
| **Emails** | Fondo negro titanio y el mismo dorado que la app (`#D8B25E`); texto Inter y cifras protagonistas en Big Shoulders. | `supabase/functions/_shared/email-styles.ts` |
| **Cards para compartir** | Historia de 1080 × 1920 con márgenes seguros: foto real con el tratamiento anterior fundida a negro (o el mapa muscular en dorado), una cifra en Big Shoulders, dos o tres de apoyo y el AP con autopilotplan.com al pie, sin el nombre de la marca. | `STORY` + `storyCanvas.ts` (`WorkoutStoryShare`, `ScanShareCard`), `ShareStory.swift` (`WorkoutShareCard`, `ScanShareCardView`) |
| **Live Activity** | El AP dorado en la pantalla de bloqueo y en la isla dinámica, cifras en Big Shoulders y solo el dorado como acento. | `native/AutopilotWidgets` |

Prohibido: el motivo como relleno o patrón, más de un AP por vista, o dibujarla con otra geometría, otras fuentes de cifras y otros dorados.

## Pendiente
- Plantilla de las guías PDF.
- Regenerar los vídeos de técnica ya existentes con el nuevo tratamiento.
- Celebración de récord en la app nativa (hoy solo existe en la web).
