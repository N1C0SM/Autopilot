# Composición de pantallas

## Landing (web, móvil y escritorio)

La web se viste como la app: bloques de blanco roto con nuestras figuras en grande y bloques de carbón con las pantallas (`AppleLanding.tsx`), en este orden:

1. **Portada**: titular a la izquierda y, a la derecha, el press banca con una serie que se marca de verdad (`LiveSet`).
2. **Una tarde con Autopilot**: cuatro móviles en orden, cada uno con su hora.
3. **¿Con qué entrenas?**: eliges material y al tocar una figura se mueve.
4. **Las cuentas las hace Autopilot**: carga, escáner y comidas, con sus gráficas.
5. **Planes, dudas y cierre** (`CoverCta`, el mismo en todas las páginas).

Reglas: títulos a la izquierda y de un solo color, sin antetítulos, sin iconos sueltos, sin fotos de archivo, sin brillos y sin secciones que aparezcan al hacer scroll. Solo se mueve la figura de la portada; lo demás, cuando se toca.

## Páginas públicas interiores

`PublicLayout` + `PageHero` + contenido en tarjetas sin borde. Tablas que no caben en móvil se convierten en lista (ver `PlanDifferences`).

## App (iPhone, Android, Mac)

- Título grande de pantalla (`type-large-title`), barra inferior flotante en píldora (móvil) o barra lateral (escritorio).
- Lo primero que se lee es una **cifra o una portada**: kcal del día, kg levantados, mejor marca, foto de la sesión.
- Portadas: foto real a sangre con degradado negro abajo y el titular encima, `rounded-[28px]`.
- Listas de datos: `ListGroup` con miniaturas reales a la izquierda.
- Estados vacíos y de descanso: `EmptyState` (`photo` o `rest`), nunca solo un icono pequeño.
- Escritorio: mismo contenido con más aire; nada se aplasta ni queda vacío a la derecha (las cabeceras en columnas flex llevan `shrink-0`).

## Acceso y cuentas

Negro, halo dorado, «Autopilot» en dorado arriba, icono o avatar circular, titular redondeado, campos y botón en píldora. «¿Quién entrena?» sigue la misma estructura: una fila píldora por cuenta (avatar, nombre, correo) y «Añadir cuenta».

## Estados

| Estado | Cómo |
|---|---|
| Cargando | `Skeleton` con la forma final; sin spinners a pantalla completa salvo el arranque. |
| Vacío | `EmptyState` con acción si la hay. |
| Error de red | `EmptyState` con `WifiOff` y «Reintentar»; nunca perder datos guardados. |
| Éxito / récord | Háptica + `RecordCelebration` o resumen; sin toasts genéricos para momentos importantes. |

## Hoy y Ajustes (12-2026, vigente)

- **Hoy** responde a «¿qué hago hoy?»: la semana (mismos círculos que el calendario de la racha), la sesión con **una** acción («Empezar»; tocar la foto abre los ejercicios) y tres tarjetas `ProgressPanel`: Tu semana, Comidas y Tu físico. En ancho, van a la derecha de la sesión. Los récords viven solo en Progreso.
- **Ajustes**: tu cuenta arriba (foto, nombre y correo; abre «Perfil») y grupos sin título; dentro de cada página, las cabeceras de grupo en gris. Iconos en blanco sobre su losa, sin dorado.
- **Entreno**: cada rutina es una portada (`RoutineHero`) con el mismo dibujo que la sesión de Hoy y un tramo por sesión. Las sesiones y las rutinas propias son filas con su foto en círculo; borrar, editar y aplicar van en «···». La sesión abre con título grande y una línea (minutos, ejercicios y series), sin fichas de cifras.
