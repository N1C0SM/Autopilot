# Firma de marca: el monograma AP

Objetivo: Autopilot se reconoce **sin logo**. Si tapas la marca en una pantalla, tarjeta, vídeo, email, notificación o post, se tiene que seguir sabiendo que es Autopilot.

## Las piezas

| Pieza | Regla | Dónde vive |
|---|---|---|
| **Símbolo** | Desde el 29-12-2026, la A plegada del icono: un trazo que sube y otro que baja en sombra, en un solo color. Es el logo pequeño (barras laterales, cabeceras, acceso). **Una sola por vista.** | `BrandMark` (`src/shared/components/ui/brand-mark.tsx`, `Components.swift`), `native/Shared/BrandShape.swift` |
| **Icono** | La A plegada: un trazo que sube, en luz, y otro que baja, en sombra; oliva (`#C9D698` → `#AFBE78`) sobre negro cálido, de frente, grande y sin nada encima. Mismo icono en iPhone, Mac, web, PWA y Android (`scripts/gen-icon.mjs`). En Ajustes › Apariencia se eligen otras combinaciones de color y las mascotas. | `scripts/gen-icon.mjs` (único origen), `AppIconMark` (`src/shared/components/ui/app-icon-mark.tsx`, `Components.swift`), `FoldedA` |
| **Carga** | El indicador del sistema, sin la marca (decisión del dueño, 28-12-2026). El AP solo sale en acceso, bienvenida, icono, pantalla de bloqueo y tarjetas para compartir. | `Spinner` (web), `BrandLoader` (nativo, envuelve `ProgressView`) |
| **Cifras** | Las cifras protagonistas (kg, %, récords, kcal) van en la letra redondeada del sistema (SF Pro Rounded) y `tabular-nums`. El resto del texto, en SF Pro. | `.type-figure`, `font-figure` / `Font.figure(size:)` |
| **Movimiento** | Sereno: aparecer y desplazarse poco, sin rebotes. `--ease-brand`, `--dur-brand` (360 ms). | `src/index.css` |
| **Háptica** | Fuerte, suave, fuerte (2-1-2, la cadencia de una repetición) **solo** al cerrar una serie. | `hapticSignature()`, `Haptics.signature()` |
| **Foto y vídeo** | Gradación ámbar cálida, negros profundos, saturación ≈85 %, grano fino y fundido a negro en el tercio inferior. | Prompt de `supabase/functions/exercise-video` |
| **Emails** | Fondo negro y el mismo dorado que la app (`#FFE27A`). | `supabase/functions/_shared/email-styles.ts` |
| **Cards para compartir** | Historia de 1080 × 1920 con márgenes seguros: foto real con el tratamiento anterior fundida a negro (o los músculos en barras doradas), texto a la izquierda, una cifra protagonista, dos o tres de apoyo y la firma en una línea. | `STORY` + `storyCanvas.ts` (`WorkoutStoryShare`, `ScanShareCard`), `ShareStory.swift` (`WorkoutShareCard`, `ScanShareCardView`) |
| **Live Activity** | El AP dorado en la pantalla de bloqueo y en la isla dinámica, cifras redondeadas y solo el dorado como acento. | `native/AutopilotWidgets` |

Prohibido: el motivo como relleno o patrón, más de un AP por vista, o dibujarla con otra geometría, otras fuentes de cifras y otros dorados.

## Pendiente
- Plantilla de las guías PDF.
- Regenerar los vídeos de técnica ya existentes con el nuevo tratamiento.
- Celebración de récord en la app nativa (hoy solo existe en la web).
