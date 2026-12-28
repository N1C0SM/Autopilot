# Lenguaje de diseño de Autopilot

Autopilot es **un solo producto** en cuatro sitios: la web (landing), la app de iPhone, la de Android y la de Mac. Todo tiene que parecer hecho por el mismo equipo y el mismo día. Este documento es la referencia: si una pantalla nueva no cumple algo de aquí, se corrige la pantalla, no el documento.

Documentos:

- [README.md](README.md) — principios y reglas (este archivo).
- [tokens.md](tokens.md) — colores, tipografía, radios, espacios y movimiento, con sus clases.
- [componentes.md](componentes.md) — piezas reutilizables y cuándo usar cada una.
- [pantallas.md](pantallas.md) — cómo se compone cada tipo de pantalla (landing, app, acceso, estados vacíos).
- [checklist.md](checklist.md) — revisión obligatoria antes de publicar una versión.

## Principios (rediseño 12-2026: «que se sienta de Apple»)

Fuentes: guías de Apple y sesiones de la WWDC 2025 («Meet Liquid Glass» y «Get to know the new design system»), resumidas en el documento de la fase 1 del rediseño.

1. **El producto es el protagonista.** Fotos reales de ejercicios, el teléfono con la interfaz real, cifras de verdad. Nada de ilustraciones infantiles ni iconos sueltos donde cabe una imagen.
2. **La paleta de Autopilot.** Fondo negro puro (#000; en claro, gris cálido muy claro), tarjetas antracita #1C1C1E, controles #2C2C2E y texto secundario de alto contraste. El dorado de marca (#C6A15B) es el único acento.
3. **Superficies planas.** Tarjetas sin borde, brillo ni sombra, como las listas agrupadas de iOS: las separan el color y el espacio.
4. **Un solo acento, plano y escaso.** El dorado del icono (#C6A15B), sin degradado ni halo, solo para tres cosas: la acción principal, el avance y lo hecho. **Lo elegido** (filtros, fichas, descansos, iconos) va en blanco sobre negro (`choiceFill` en la app, `bg-foreground text-background` en la web); una foto o tarjeta elegida, con filo del color del texto; en listas, la marca dorada. **Los iconos que decoran** van en el color del texto sobre un círculo neutro (`RoundIcon` / `IconTile`), nunca en dorado. Las cifras grandes van en blanco.
5. **La letra del sistema.** SF Pro para todo (en la web, `-apple-system` con Inter de respaldo) y SF Pro Rounded para las cifras. Escala de iOS: 34 / 28 / 22 / 20 / 17 / 15 / 13, títulos en negrita y alineados a la izquierda.
6. **Sin mayúsculas.** Títulos y etiquetas en minúsculas normales. La etiqueta pequeña encima de un título es una línea de 13 pt en gris (`.eyebrow()` / `type-kicker`), nunca en mayúsculas espaciadas.
7. **Formas de iOS.** Tarjetas de 22, portadas y hojas de 28, cápsula en botones, campos y barra de pestañas, y radios concéntricos dentro de las tarjetas. Los mismos radios en la web y en la app.
8. **Navegación del sistema.** En la app, `TabView`, títulos grandes que se pliegan, flecha, menús, alertas, interruptores y control segmentado de iOS, sin imitaciones. El cristal solo va en barras y controles flotantes, nunca en el contenido, y los iconos de las barras van en el color del texto. El entreno a medias va sobre la barra, como el reproductor de Música. La web copia esas formas.
    - Guardar va en la barra, apagado hasta que cambias algo; las hojas se cierran con la equis del sistema (`SheetCloseButton`).
    - Las alertas preguntan en el título («¿Descartar este entreno?») y dicen en una línea lo que se pierde.
9. **Un solo juego de iconos.** SF Symbols en la app y su equivalente de trazo (Lucide) en la web, con el mismo símbolo para lo mismo.
10. **Cada pantalla responde a una pregunta.** Lo importante primero, el detalle en capas y una sola acción principal; lo secundario, en «···» o en una hoja.
11. **Movimiento físico y opcional.** Animaciones de sistema (muelle), háptica en cada confirmación y respeto a «Reducir movimiento» y «Reducir transparencia».
12. **Accesible siempre.** Zonas táctiles de 44 pt, contraste AA, texto que crece con el tamaño de letra de iOS y contenido que VoiceOver puede leer.
13. **Solo verdades.** Ninguna cifra, testimonio o función inventada. Lo de pago dice en qué plan está; lo oculto en Admin no se anuncia en ningún sitio.

## Lo que siempre se reutiliza

| Necesito… | Uso |
|---|---|
| Un estado vacío o de descanso | `EmptyState` (con `photo` para foto de marca, `rest` para la noche con luna) |
| Una foto de entrenamiento genérica | `BRAND_PHOTOS` de `src/shared/lib/brandPhotos.ts` |
| La foto de un ejercicio concreto | `useExerciseImages(nombres)` |
| Un ejercicio en movimiento (clip de técnica en bucle sobre su foto) | `ExerciseThumb` / `ExerciseMedia` con `video` (web, `ExerciseLoop`) y `ExerciseThumb` / `ExerciseHeroMedia` (app, `ExerciseLoopView`); reglas en `src/shared/lib/exerciseLoop.ts` |
| Portada de sesión o foto de comida | `useSessionCover` / `useMealPhoto` (IA, con respaldo) |
| Cabecera de página pública | `PageHero` dentro de `PublicLayout` |
| Lista de ajustes | `ListGroup` + `ListRow` |
| Título de sección en la app | `SectionHeader` |
| Pantallas de acceso | piezas de `src/app/components/auth/AuthScreenParts.tsx` |

Si algo de esta tabla no sirve, se amplía el componente común. No se copia y se modifica en una pantalla.

## Firma de marca

Lee `marca.md`. La regla es que **Autopilot se reconozca sin logo**: el monograma AP, las cifras redondeadas, el dorado único, el loader con el AP y la háptica 2-1-2.

**Densidad (28-12-2026, decisión del dueño):** la del entreno activo, en todas las pantallas. Letra 28 / 24 / 20 / 17 / 16 / 14 / 13, tarjetas con 16 de margen, botones de 46, portadas de 190–270 y círculos de 54. Nada de texto, cifras o aire gigantes: parecía una app para gente con baja visión. Quien necesite más tamaño lo tiene con el texto del sistema.
