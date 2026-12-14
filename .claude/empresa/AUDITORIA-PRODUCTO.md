# Auditoría de producto — app nativa (Fase 1 · Discovery)

Fecha: 2026-12-14 · Alcance: `native/Autopilot` (SwiftUI, ~33.600 líneas). La web se cambia en paralelo, según `AGENTS.md`.
Leyenda: [HECHO] visto en el código · [OBS] conocimiento del mercado, no verificado hoy · [PROP] propuesta.

## 1. Estado actual [HECHO]
- Pestañas de usuario: Hoy · Ejercicios · Nutrición · Progreso (+ Ajustes). Rutinas, Escáner y Entreno dentro de Hoy.
- Ya hay: entreno activo con borrador local, RIR/RPE, PRs, superseries/dropsets (parcial), Live Activity, HealthKit (solo peso corporal), mapa muscular, biblioteca sincronizada, escáner, planificador con IA, Admin completo.
- Design system propio (`Design/Theme.swift`, `Components.swift`, `.claude/design/`): se mantiene; no se rehace.
- Higiene: 0 TODO, 1 `print`, 6 `try!` (regex/JSON estáticos: bajo riesgo).

## 2. Hallazgos priorizados
**P0 — críticos**
- (Negocio, fuera de la app) 3 Payment Links entregan el PDF sin verificar el pago (`ESTADO.md`).

**P1 — experiencia**
1. No se puede **sustituir un ejercicio** durante el entreno (0 coincidencias). Hevy, Strong y Fitbod lo tienen [OBS].
2. No hay **detección de estancamiento ni descarga (deload)** (0 coincidencias): justo lo que debería hacer un «autopiloto».
3. **HealthKit solo lee peso**: faltan sueño, FC en reposo, HRV y pasos, necesarios para la recuperación (WHOOP, Athlytic [OBS]).
4. **Estados vacío, carga y error** no son homogéneos: no se usa `ContentUnavailableView` y solo hay 3 cargas con `redacted`/`ProgressView`.
5. **Tipografía con tamaños fijos** (`.system(size:)` en ~60 sitios): no respeta Dynamic Type (accesibilidad).

**P2 — diseño y arquitectura**
- Archivos de más de 1.000 líneas (`Training.swift`, `TrainView`, `AccountView`, `OtherViews`, `Components`): conviene partirlos por responsabilidad.
- e1RM solo en 4 archivos: falta una curva de fuerza estimada por ejercicio en Progreso.
- El volumen por grupo muscular y semana frente al objetivo (estilo RP Hypertrophy [OBS]) no se muestra.

**P3 — diferenciación**
- Coach con IA que razona sobre el historial real (estancamientos, ajustes) y muestra su incertidumbre.
- Puntuación de preparación diaria (sueño + HRV + carga reciente) que ajusta la sesión de Hoy.
- Modelo de modalidades extensible (fuerza / cardio / movilidad) sin forzarlo todo a series y repeticiones.

## 3. Benchmark resumido [OBS]
| Referente | Lo mejor | Cómo superarlo |
|---|---|---|
| Hevy / Strong | registro rápido, historial por ejercicio | igual de rápido, pero con progresión automática |
| Fitbod / Future | plan adaptativo | explicar el porqué de cada ajuste |
| RP / Alpha Progression | volumen por músculo, feedback | feedback integrado sin pantallas extra |
| WHOOP / Athlytic | recuperación | preparación que cambia la sesión, no solo un número |
| MacroFactor | tendencia de peso y gasto | ya existe nutrición: añadir la tendencia suavizada |

## 4. Posicionamiento [PROP]
Autopilot = el entrenador que decide por ti y te explica por qué: plan, registro, progresión y recuperación en un solo flujo, para quien entrena fuerza y no quiere pensar la programación.

## 5. Roadmap de implementación [PROP]
Cada paso en Swift y en la web a la vez, con tests y build.
1. Sustituir un ejercicio en el entreno activo (P1.1).
2. Estados vacío, carga y error compartidos + Dynamic Type en `Theme` (P1.4–5).
3. HealthKit: sueño, FC en reposo, HRV y pasos → tarjeta de recuperación en Hoy (P1.3).
4. Estancamiento y descarga en `Progression.swift` + aviso en Hoy (P1.2).
5. Progreso: e1RM por ejercicio y volumen semanal por músculo (P2).
6. Coach con IA sobre el historial (P3).
