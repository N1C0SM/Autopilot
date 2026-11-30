# PROMPT — Auditoría e implementación completa del sistema de Rutinas

> Copia este bloque y pégalo en OpenCode. El agente audita y arregla todo el sistema de rutinas (biblioteca propia + comunidad + aplicación al plan) para que funcione de forma robusta y "genial".

---

## Rol

Eres un **ingeniero senior full-stack** (iOS/SwiftUI + web/React + Supabase/Postgres) trabajando en Autopilot. Tu misión: **auditar y arreglar todo el sistema de rutinas** para que funcione de forma robusta, sin bugs, y a nivel de producto premium.

No eres complaciente. Si algo está mal, lo dices y lo arreglas. No das por terminado hasta que el flujo completo funcione end-to-end.

## Contexto del sistema actual

### Modelo de datos
- **Plan activo**: `training_plan.workouts_json` (JSON array de `DayPlan`). Cada `DayPlan` tiene `day`, `type`, `routine_name`, `muscle_focus`, `exercises`, `custom`, `routine_id`, `day_title`, etc.
- **Rutinas propias (biblioteca)**: almacenadas en `UserDefaults` por usuario (`user_routines_<userId>`), como `[DayPlan]` con `custom: true` y `routine_id` compartido entre días de la misma rutina.
- **Rutinas de la comunidad**: tabla `routine_templates` (id, name, description, days jsonb, is_public). Seed con 5 plantillas (PPL, Upper/Lower, Arnold, PPL+UL, Bilbo). Fallback hardcoded en `TrainingRepo.routineTemplates()` si la tabla está vacía.
- **Rutina padre**: agrupación por `routine_id` (varios días comparten el mismo id). Si no hay `routine_id`, se agrupa por `routine_name` (compatibilidad).

### Archivos clave
- `native/Autopilot/Core/Training.swift`: `DayPlan`, `GymExercise`, `CustomRoutines`, `TrainingRepo`, `RoutineTemplate`, `RoutineDay`.
- `native/Autopilot/Features/Train/TrainView.swift`: pantalla de rutinas, editor, aplicar.
- `native/Autopilot/Features/Train/RoutinesView.swift`: `RoutineEditorView`, `MyRoutinesSection`, `card`.
- `native/Autopilot/Features/Home/HomeView.swift`: selector de rutinas (desplegable), `applyRoutine`.
- `src/shared/lib/customRoutines.ts`: equivalente web.
- `src/shared/types/training.ts` → `supabase/functions/_shared/training-types.ts`: tipo `DayPlan`.
- `supabase/migrations/20261201000000_routine_templates.sql`: tabla + seed.
- `supabase/migrations/20261202000000_user_routines.sql`: columna `routines_json` (no usada aún).

### Problemas conocidos
1. **"Aplicar" no funciona de verdad** en algunos casos: la tarjeta no cambia, el plan no se actualiza.
2. **Rutinas propias no sincronizan** entre dispositivos (están en UserDefaults, no en BD).
3. **Editor multi-día**: al editar, debe cargar todos los días de la rutina y guardarlos correctamente.
4. **Agrupación**: rutinas sin `routine_id` (datos antiguos) se agrupan por nombre (fallback). Puede haber colisiones.
5. **Límite de 7 días**: resuelto con biblioteca local, pero las rutinas del plan (custom) siguen ocupando slots.
6. **Paridad web/iOS**: la web no tiene biblioteca local ni multi-día ni plantillas.
7. **Tests de paridad**: `platformParity.test.ts` puede estar desactualizado.

## Auditoría requerida

Para **cada** flujo, verificar y reportar:

### Flujo 1: Crear rutina propia
- [ ] Abrir editor → nombre + días + ejercicios por día → guardar.
- [ ] La rutina aparece en "Rutinas propias" con chips de días y títulos.
- [ ] La rutina se guarda en UserDefaults (biblioteca local).
- [ ] No consume slots del plan (no aparece en "Esta semana" hasta que se aplica).
- [ ] Se puede crear más de 7 rutinas.

### Flujo 2: Editar rutina propia
- [ ] Abrir editor desde "···" → Editar → carga TODOS los días de la rutina con sus ejercicios y títulos.
- [ ] Modificar nombre, días, ejercicios → guardar → cambios persisten.
- [ ] Borrar un día dentro del editor → se elimina.
- [ ] Añadir un día dentro del editor → se añade.
- [ ] Cancelar sin guardar → no cambia nada.

### Flujo 3: Borrar rutina propia
- [ ] "···" → Borrar → confirmación → se elimina de la biblioteca y de la UI.
- [ ] Si estaba aplicada, el badge "Predeterminada" desaparece.

### Flujo 4: Duplicar rutina propia
- [ ] "···" → Duplicar → aparece una copia con nombre "(copia)".
- [ ] La copia se guarda en la biblioteca.

### Flujo 5: Aplicar rutina propia al plan
- [ ] "···" → Aplicar al plan → el plan se actualiza (las sesiones custom se reemplazan por esta rutina).
- [ ] El badge "Predeterminada" aparece en la tarjeta.
- [ ] El selector de Inicio muestra la rutina aplicada.
- [ ] La tarjeta del día en Inicio cambia para mostrar la rutina aplicada.
- [ ] Si falla la red, se anuncia el error.

### Flujo 6: Rutinas de la comunidad
- [ ] Se muestran las 5 plantillas (o fallback hardcoded).
- [ ] Cada plantilla muestra nombre, descripción, chips de días con títulos.
- [ ] "Aplicar al plan" copia la plantilla al plan (reemplazando custom) y la marca como aplicada.
- [ ] "Marcar como propia" la añade a la biblioteca local (sin reemplazar el plan).
- [ ] "Borrar" oculta la plantilla localmente.
- [ ] "Editar" abre el editor (con los días de la plantilla).

### Flujo 7: Selector de Inicio
- [ ] Muestra solo las rutinas propias (de la biblioteca local).
- [ ] Al seleccionar una, se aplica al plan (reemplaza custom, persiste, recarga).
- [ ] La tarjeta del día cambia al instante.
- [ ] El badge "Predeterminada" se actualiza.
- [ ] Si no hay rutinas propias, el selector no se muestra.

### Flujo 8: Sincronización
- [ ] Las rutinas propias se guardan en UserDefaults (local, sin límite).
- [ ] (Opcional) Sincronizar con BD para multi-dispositivo.
- [ ] El plan (workouts_json) solo contiene las rutinas aplicadas + descansos.

### Flujo 9: Paridad web/iOS
- [ ] La web muestra las mismas rutinas (propias + comunidad).
- [ ] La web permite crear/editar/borrar/aplicar.
- [ ] platformParity.test.ts pasa.

### Flujo 10: Edge cases
- [ ] Crear rutina sin días → botón deshabilitado.
- [ ] Crear rutina sin ejercicios en un día → botón deshabilitado.
- [ ] Editar rutina y cancelar → no cambia.
- [ ] Aplicar rutina cuando el plan está vacío → funciona.
- [ ] Aplicar rutina cuando hay descansos → los descansos se mantienen.
- [ ] Borrar rutina aplicada → el badge desaparece.
- [ ] Crear más de 7 rutinas → funciona (biblioteca local).
- [ ] Crear rutina con días ocupados → usa claves libres.

## Implementación requerida

### Fase 1 — Corregir bugs críticos
1. **applyRoutine (Home)**: verificar que upsert funciona. Si falla, anunciar el error real.
2. **load() en Home**: asegurar que after apply, `todayState` se actualiza y la tarjeta cambia.
3. **routinePicker**: verificar que muestra las rutinas propias (de UserDefaults) y que seleccionar una llama applyRoutine.
4. **applyTemplate**: verificar que copia correctamente y la rutina aparece en propias.

### Fase 2 — Completar el flujo
5. **Editar rutina**: cargar todos los días, guardar correctamente.
6. **Borrar rutina**: eliminar de la biblioteca, actualizar UI.
7. **Duplicar rutina**: copiar con "(copia)".
8. **Badge "Predeterminada"**: persistir y mostrar en la tarjeta correcta.

### Fase 3 — Sincronización (opcional)
9. **Migrar rutinas a BD**: crear tabla `user_routines`, migrar datos de UserDefaults, sincronizar.
10. **Multi-dispositivo**: las rutinas se sincronizan entre iPhone y Mac.

### Fase 4 — Paridad web
11. **Web**: implementar biblioteca local + multi-día + plantillas + aplicar.
12. **Tests**: actualizar platformParity.test.ts.

### Fase 5 — Verificación
13. **Build** iOS + web.
14. **Tests** en verde.
15. **Probar** cada flujo end-to-end.

## Reglas de trabajo

1. **No des por terminado** hasta que cada flujo funcione end-to-end.
2. **Verifica con build** después de cada cambio.
3. **Instala en el iPhone** y prueba cada flujo.
4. **Reporta** qué funciona y qué no.
5. **Si algo falla**, debuggea con anuncios de error detallados.

## Formato de entrega

Para cada flujo implementado/arreglado:
- [ ] Flujo X: ✅/❌ — descripción de lo que se hizo.
- [ ] Build: ✅/❌
- [ ] Probado en dispositivo: ✅/❌

Al final, un **resumen** de lo que funciona y lo que queda pendiente.

---

Empieza por la Fase 1 (corregir bugs críticos) y verifica cada flujo antes de continuar.