// Única fuente de "Hecho verificado". Cada entrada apunta a código y tests reales;
// evidence.test.ts falla si algún archivo desaparece, así el Roadmap no puede mentir.
export interface CodeEvidence { title: string; summary: string; files: string[]; tests: string[] }

export const codeEvidence: CodeEvidence[] = [
  { title: 'Rutinas personalizadas', summary: 'Editor semanal por grupos musculares', files: ['src/app/components/dashboard/PlanEditor.tsx'], tests: ['src/shared/lib/planShield.test.ts'] },
  { title: 'Seguimiento en sala', summary: 'Registro de series, repeticiones, carga y RPE', files: ['src/app/components/dashboard/WorkoutTracker.tsx'], tests: ['src/shared/lib/workoutSet.test.ts'] },
  { title: 'Sobrecarga progresiva', summary: 'Propone subir peso, añadir rep, mantener o repetir', files: ['src/shared/lib/workoutProgression.ts', 'src/app/components/dashboard/WorkoutTracker.tsx'], tests: ['src/shared/lib/workoutProgression.test.ts'] },
  { title: 'Scan Corporal (V1)', summary: 'Foto opcional y estimación orientativa', files: ['supabase/functions/analyze-physique/index.ts'], tests: ['src/shared/lib/scanApply.test.ts'] },
  { title: 'Nutrición básica', summary: 'Calorías de mantenimiento y objetivo, proteína diaria', files: ['src/shared/lib/nutrition.ts', 'supabase/functions/_shared/nutrition.ts'], tests: ['src/shared/lib/nutrition.test.ts'] },
  { title: 'Sustitución inteligente', summary: 'Alternativas por músculo y disciplina', files: ['src/app/components/dashboard/ExerciseSwap.tsx'], tests: [] },
  { title: 'Dynamic Island & Lock Screen (Live Activities)', summary: 'Live Activity nativa del entreno, descanso, pausa y resumen', files: ['native/Autopilot/Features/Train/WorkoutActivityController.swift', 'native/AutopilotWidgets/WorkoutLiveActivity.swift', 'native/AutopilotWidgets/WorkoutActivityAttributes.swift'], tests: ['src/shared/test/platformParity.test.ts'] },
  { title: 'Objetivos de macronutrientes', summary: 'Proteína, carbohidratos y grasa según tus datos', files: ['src/shared/lib/nutrition.ts'], tests: ['src/shared/lib/nutritionMacros.test.ts'] },
  { title: 'Registro diario de comidas', summary: 'Marcas cada comida y el anillo del día se llena', files: ['src/app/components/dashboard/MealsList.tsx'], tests: ['src/shared/lib/mealsDone.test.ts', 'src/app/components/dashboard/MealsList.test.tsx'] },
  { title: 'Ajuste nutricional según objetivo', summary: 'Las calorías y los macros cambian con tu objetivo y tu escáner', files: ['src/shared/lib/scanApply.ts'], tests: ['src/shared/lib/scanApply.test.ts'] },
  { title: 'Tarjeta de entrenamiento para compartir', summary: 'Resumen, récords, niveles, logros, músculos y volumen', files: ['src/app/components/dashboard/WorkoutStoryShare.tsx', 'native/Autopilot/Features/Train/WorkoutSummaryView.swift'], tests: ['src/shared/lib/workoutWins.test.ts'] },
  { title: 'Historial y estadísticas de entrenamiento', summary: 'Calendario, marcas y evolución de cada ejercicio', files: ['src/app/components/dashboard/WorkoutCalendar.tsx', 'src/shared/lib/workoutMetrics.ts'], tests: ['src/shared/lib/workoutMetrics.test.ts'] },
  { title: 'Entrenamiento en isla dinámica y bloqueo', summary: 'Live Activity del entreno y el descanso', files: ['native/Autopilot/Features/Train/WorkoutActivityController.swift', 'native/AutopilotWidgets/WorkoutLiveActivity.swift'], tests: ['src/shared/test/platformParity.test.ts'] },
  { title: 'Inicio rápido de rutinas', summary: 'El widget «Próximo entreno» lo empieza de un toque', files: ['native/AutopilotWidgets/StreakWidget.swift'], tests: [] },
  { title: 'Sincronización con Apple Health', summary: 'Cada entreno se guarda en Salud', files: ['native/Autopilot/Core/HealthKitManager.swift'], tests: [] },
  { title: 'Comunidad Autopilot', summary: 'Rutinas de la comunidad con autor y revisión', files: ['src/app/components/admin/AdminRoutines.tsx', 'supabase/migrations/20261231130000_routine_review.sql'], tests: ['src/shared/lib/routineReview.sql.test.ts', 'src/shared/lib/communityRoutines.test.ts'] },
  { title: 'Retos y tablas de clasificación (Leaderboards)', summary: 'Retos propios y ranking semanal con amigos', files: ['src/shared/lib/challenges.ts', 'src/shared/lib/friendRanking.ts'], tests: ['src/shared/lib/challenges.test.ts', 'src/shared/lib/friendRanking.sql.test.ts'] },
  { title: 'Dashboard Web', summary: 'La app entera también en la web', files: ['src/app/pages/Dashboard.tsx'], tests: ['src/shared/test/platformParity.test.ts'] },
];

/** Lo que está hecho y nunca estuvo en ninguna versión del Roadmap. Igual que `OffPlan.never` en la app; el test comprueba los archivos. */
export const neverPlanned: { title: string; file: string }[] = [
  { title: 'Racha semanal y calendario', file: 'src/shared/lib/habit.ts' },
  { title: 'Logros con medalla', file: 'src/app/components/habit/AchievementsGrid.tsx' },
  { title: 'Niveles por músculo', file: 'src/shared/lib/muscleRanks.ts' },
  { title: 'Amigos por nombre de usuario y comparación', file: 'src/app/components/habit/FriendVersus.tsx' },
  { title: 'Grupos de amigos con su ranking', file: 'src/app/components/habit/FriendGroups.tsx' },
  { title: 'Chat de grupo', file: 'src/shared/lib/groupChat.ts' },
  { title: 'Fotos, rutinas y medallas en el chat de grupo', file: 'src/app/components/habit/ChatAttach.tsx' },
  { title: 'Invitación tras el primer entreno', file: 'src/app/components/habit/TrainTogether.tsx' },
  { title: 'Denunciar y bloquear', file: 'src/shared/lib/safety.ts' },
  { title: 'Un premio por cada medalla', file: 'src/shared/lib/rewards.ts' },
  { title: 'Rutinas compartidas con amigos', file: 'src/app/components/dashboard/ShareRoutineSheet.tsx' },
  { title: 'Recorrido con la pantera', file: 'src/app/components/dashboard/AppTour.tsx' },
  { title: 'Preguntar a la pantera', file: 'src/app/components/dashboard/HelpChat.tsx' },
  { title: 'Empezar con una foto', file: 'src/app/components/onboarding/PhotoStart.tsx' },
  { title: 'Sonido al acabar el descanso', file: 'src/shared/lib/restAlarm.ts' },
  { title: 'Mascotas de perfil e iconos de la app', file: 'src/shared/lib/avatarChoices.ts' },
  { title: 'Comidas según tus gustos', file: 'src/shared/lib/foodPrefs.ts' },
  { title: 'Aviso al entrenar en descanso', file: 'src/app/components/dashboard/ScheduledRestWarning.tsx' },
  { title: 'Una cuenta para administrar y entrenar', file: 'src/shared/lib/adminMode.ts' },
  { title: 'Dinero: lo que te queda al mes', file: 'src/shared/lib/adminMoney.ts' },
  { title: 'Sugerencias de los usuarios', file: 'src/shared/lib/feedback.ts' },
  { title: 'Preguntar a la IA en Admin', file: 'supabase/functions/_shared/admin-chat.ts' },
  { title: 'App de Mac', file: 'native/project.yml' },
];

// Tareas que el código no puede demostrar (tiendas, cobros reales, dispositivos).
// Las responde `check_launch` (20261231150000_launch_check.sql) con datos de verdad.
export const needsRealWorldProof = ['Suscripción Plus y cuenta gratuita', 'Estabilidad para publicación oficial'];

const key = (t: string) => t.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
export function evidenceLabel(e: CodeEvidence) {
  return `Verificado en código · ${e.summary} (${[...e.files, ...e.tests].join(', ')})`;
}
export function findEvidence(title: string) { return codeEvidence.find(e => key(e.title) === key(title)); }
export function isCodeVerified(evidence: string) { return evidence.startsWith('Verificado en código'); }

/** Cambios necesarios para que el Roadmap refleje la realidad del código. */
export function reconcile<T extends { id: string; title: string; status: string; evidence: string }>(items: T[]) {
  const patches: { id: string; status: string; evidence: string }[] = [];
  for (const item of items) {
    const ev = findEvidence(item.title);
    if (ev) {
      const label = evidenceLabel(ev);
      if (item.status !== 'done' || item.evidence !== label) patches.push({ id: item.id, status: 'done', evidence: label });
    } else if (item.status === 'done' && isCodeVerified(item.evidence)) {
      // La prueba de código ya no existe: deja de afirmarse como hecho.
      patches.push({ id: item.id, status: 'pending', evidence: '' });
    }
  }
  return patches;
}

/** Lo que ha entrado ya en la versión actual sin estar en ella: tareas hechas que eran de versiones posteriores, en su orden. */
export function broughtForward<T extends { title: string; version_id: string | null }>(items: T[], versionIds: string[], current: string | undefined): T[] {
  const now = versionIds.indexOf(current ?? '');
  const at = (item: T) => versionIds.indexOf(item.version_id ?? '');
  return items.filter(item => at(item) > now && findEvidence(item.title)).sort((a, b) => at(a) - at(b));
}
