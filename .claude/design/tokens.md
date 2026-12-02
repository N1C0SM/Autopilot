# Tokens

Los valores viven en `src/index.css` (variables CSS y clases `type-*`, `btn-*`) y `tailwind.config.ts`. Usa siempre las clases; no escribas colores ni tamaños sueltos.

## Color

Escala de superficies: cuatro pasos sobre negro, ni uno más. Una tarjeta no lleva borde; lo que la separa es el escalón de color.

| Token | Valor | Uso |
|---|---|---|
| `bg-background` | `#000` | Fondo de toda pantalla. En superficies de email se usa el negro titanio `#0B0A0A`. |
| `bg-card` | `240 5% 8%` (`#141416`) | Tarjetas, grupos de ajustes, filas. |
| `bg-secondary` | `240 5% 16%` (`#29292C`) | Superficie dentro de tarjeta: campos, chips, botón secundario. |
| `bg-accent` | `240 5% 21%` (`#333338`) | Solo pulsado / fila resaltada. |
| `border` / `bg-border` | `240 4% 15%` (`#262629`) | Separadores (`sep-b`, `sep-t`); no usarlo como borde de tarjeta. |
| Borde de tarjeta | `foreground` al 6 % | Filo translúcido (`rgba(255,255,255,0.06)` en oscuro); aplicado en `.bg-card` y `SurfaceBackground`. |
| `text-foreground` | blanco | Texto principal. |
| `text-muted-foreground` | `240 4% 67%` (`#A8A8AE`) | Texto secundario (AA sobre las tres superficies). Nunca más pequeño que `type-footnote`. |
| `bg-primary` / `text-primary` | dorado único `41 61% 61%` (`#D8B25E`) | Acción principal, cifra protagonista, palabra destacada, estado activo. No introducir tonos alternativos de dorado. |
| `bg-primary/15` | dorado al 15 % | Etiquetas, fichas activas, fila «hecha». |
| `border-primary/30` | dorado al 30 % | Borde de la fila o campo activo. |
| `text-destructive` | `#FF453A` | Solo borrar, cerrar sesión o error. **Nunca el número de serie ni el fondo de una fila.** |
| `text-success` | verde | Solo confirmación real (pago, guardado). El entrenamiento no usa verde: su estado es dorado. |

Regla de estado del entrenamiento (una sola escala, la misma en web, iPhone y Mac):

| Estado | Cómo se ve |
|---|---|
| Pendiente | `bg-secondary`, número y texto en `text-muted-foreground` |
| Activo | `bg-card` + `border-primary/30`, número en `text-primary` |
| Hecho | `bg-primary/15`, check en `text-primary` |
| Fallo | Solo la etiqueta «Fallo» en `text-destructive` |

Halo de marca (detrás del elemento principal):

```tsx
<span aria-hidden className="pointer-events-none absolute … rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.14),transparent)]" />
```

Prohibido: hex sueltos, otros acentos (azul, morado, verde decorativo), degradados de varios colores, sombras de color salvo el resplandor dorado del avatar y el icono de app.

Modo claro adaptativo: el fondo y las tarjetas son blanco puro (`#FFFFFF`); conserva el mismo `#D8B25E` para superficies y acciones, con texto negro. Para texto dorado pequeño sobre blanco usa el token legible derivado (`--primary-text`), nunca el dorado de marca sin suficiente contraste.

## Profundidad

Desde el 12-11-2026 la app no es plana: la luz viene de arriba. Todo sale de estos tokens (`src/index.css`, con valores propios en modo claro) y de sus gemelos nativos en `Theme.swift`; no se escriben sombras ni degradados a mano.

| Pieza | Web | Nativo |
|---|---|---|
| Tarjeta | `bg-card` ya lleva `--surface-sheen` (5,5 % de blanco que se apaga en 140 px) y `--surface-shadow` (filo de 1 px arriba + sombra difusa) | `.surface(radio)` / `Card` (`SurfaceBackground`) |
| Botón dorado | `Button` por defecto (`.btn-gold`: relleno sólido `#D8B25E`, texto negro) | `PillButtonStyle` `.primary` (`GoldFill`, relleno sólido) |
| Botón secundario y segmento activo | `.btn-raised` / `TabsTrigger` activo (`--control-*`) | `.secondary` / `SegmentedPill` (`RaisedFill`) |
| Barra de pestañas | `.nav-chrome` (`--chrome-*`) | `FloatingTabBar` (`Palette.chromeTop/Bottom`) |

Para quitarla en un caso concreto: `shadow-none bg-none` en la web, `.background(Palette.card, in: …)` en nativo.

## Tipografía

Fuente única: **Inter** (`font-sans`, `font-display`, `font-rounded` apuntan a ella). Las clases `type-*` escalan con el tamaño de letra de iOS (`--type-scale`): **no uses `text-xs`, `text-sm`, `text-[11px]`…** para texto de interfaz.

| Clase | Tamaño base | Para |
|---|---|---|
| `type-display` | 40 → 72 px | Titular de sección de la landing |
| `type-large-title` | 34 px | Título de pantalla de la app |
| `font-rounded text-[28–34px] font-bold tracking-tight` | 28–34 px | Titular de tarjeta o de pantalla de acceso |
| `type-title1/2/3` | 28/22/20 px | Títulos de bloque |
| `type-headline` | 17 px semibold | Nombre de fila, botón |
| `type-body` | 17 px | Texto |
| `type-subhead` | 15 px | Descripciones |
| `type-footnote` | 13 px | Notas, fechas |
| `type-caption1` | 12 px | Etiquetas técnicas (contadores, unidades) |
| `type-caption2` | 12 px | Solo la etiqueta de la barra de pestañas |

Cifras protagonistas: `type-figure` / `font-figure` (Big Shoulders 800) con `tabular-nums`, 56–72 px en la app, hasta `clamp(…, 180px)` en la landing. Unidades al lado en `type-title3 text-muted-foreground`. Decimales en formato español (`toLocaleString("es-ES")` → `49,6`). **Una sola cifra protagonista por bloque**: si hay dos, la segunda baja de tamaño o de color.

Suelo de la interfaz: **13 px** (`type-footnote`). La única excepción es la etiqueta de la barra de pestañas, a 12 px y siempre con su icono de 22 px al lado. Prohibido `text-[10px]`, `text-[11px]`, `text-xs`.

## Radios

Cinco radios y ninguno más. En código nuevo usa las clases semánticas; `rounded-md/lg/xl/3xl` quedan como legado y se sustituyen al tocar cada pantalla.

| Clase | Radio | Para |
|---|---|---|
| `rounded-chip` | 14 px | Chips, celdas de tabla, miniaturas pequeñas, `IconTile` |
| `rounded-media` | 18 px | Foto o miniatura dentro de una tarjeta |
| `rounded-card` | 22 px | Tarjeta, grupo de lista, bloque (`rounded-2xl` es el mismo valor) |
| `rounded-sheet` | 28 px | Portada, tarjeta protagonista, hoja inferior, estado vacío con foto |
| `rounded-full` | píldora | Botones, campos, segmentado, filas de selección |

Avatares e icono de la app: círculo.

## Espacio

- Márgenes laterales: 16–20 px en móvil (`px-4`/`px-5`), 32 px en tablet (`sm:px-8`).
- Entre bloques de la app: 32 px (`mt-8`); entre secciones de la landing: una pantalla o más, según la narrativa.
- Ancho de lectura: párrafos ≤ 60 caracteres (`max-w-md`/`max-w-xl`).

## Patrones de la landing (referencia de identidad)

La landing es **la referencia de diseño**. Toda pantalla de la app debe seguir estos patrones:

### Kicker (etiqueta de sección)
```tsx
import { Kicker } from "@/shared/components/ui/kicker";
<Kicker>La experiencia</Kicker>  // → 11px bold uppercase tracking-[0.2em] text-primary
```

### Titular de bloque
```tsx
<h2 className="mt-3 text-[30px] font-bold leading-[1.15] tracking-[-0.015em] sm:text-[34px]">
  Empieza gratis<br />y decide después.
</h2>
```

### Cards con borde fino (como la landing)
```tsx
// Landing: rounded-[14px] border border-border bg-card
// App: rounded-card border border-border bg-card  (rounded-card = 22px)
<div className="rounded-card border border-border bg-card p-5">...</div>
```

### Botón primario — pill dorado h-12
```tsx
<Button variant="hero" size="lg">Empezar gratis <ArrowRight /></Button>
// → rounded-full h-12 bg-primary text-primary-foreground
```

### Botón secundario — pill outline
```tsx
<Button variant="outline" size="lg">Ver demo</Button>
// → rounded-full h-12 border border-foreground/35
```

### Foto a sangre con gradiente
```tsx
// Siempre: foto real a todo el ancho, gradiente encima, texto libre
<div className="relative overflow-hidden">
  <img className="absolute inset-0 h-full w-full object-cover" />
  <div className="absolute inset-0 bg-gradient-to-r from-background via-background/85 to-transparent" />
  <div className="relative ...">// texto encima</div>
</div>
```

### Colores secundarios de texto
```tsx
// Landing usa foreground/80 y foreground/85, no solo muted-foreground
<p className="text-foreground/80">Texto secundario prominente</p>
<p className="text-foreground/85">Texto secundario muy legible</p>
<p className="text-muted-foreground">Texto secundario estándar</p>
```

## Movimiento

- Curvas: `ease-ios` (hojas, desplazamientos) y `ease-out` (apariciones).
- Duraciones: 150 ms (toque), 200–300 ms (cambio de estado), 500–700 ms (entrada de bloque).
- Toque: `active:scale-[0.97–0.98]` + háptica (`hapticTap`, `hapticSelection`).
- Scroll narrativo: `useScrollProgress` / `pinnedProgress`; nada salta ni cambia de tamaño bruscamente.
- `prefers-reduced-motion` y «aumentar contraste»: todo estático y completo (ya lo resuelven `useScrollProgress` y `ScrollReveal`).
