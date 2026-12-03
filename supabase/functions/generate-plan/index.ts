import type { DayPlan, GymExerciseEntry } from "../_shared/training-types.ts";
import { jsonObject, errorMessage } from "../_shared/runtime-values.ts";
import { getConsumerPlan, hasCoaching, resolveFeatures } from "../_shared/entitlements.ts";
import { calcNutritionMacros, detectDiet, parseBodyWeight, nutritionMacroError, type DietType } from "../_shared/nutrition.ts";
import { parsePriorityMuscles } from "../_shared/scan-focus.ts";
import { parseScanProtocol, type ScanProtocolPlan } from "../_shared/scan-protocol.ts";
import { autopilotDays, customDays, hasAutopilotSessions, mergePlan, planAutopilotRun } from "../_shared/planMerge.ts";
const GYM_EQUIPMENT_RE = /polea|cable|mancuerna|dumbbell|kettlebell|pesa rusa|goblet|barra ol[ií]mpica|press banca|m[aá]quina|prensa|smith|multipower|landmine|lastr|disco|barra t\b|trap bar|glute-ham|ghr|farmer/i;
function isBodyweightOk(ex: { name?: string | null; exercise_type?: string | null }): boolean {
  if (ex.exercise_type === "Gimnasio") return false;
  return !GYM_EQUIPMENT_RE.test(ex.name || "");
}
import { applyWeightEstimation } from "../_shared/exercise-weight-estimation.ts";
import { serve } from "https://deno.land/std@0.190.0/http/server.ts";
import { createClient } from "npm:@supabase/supabase-js@2.57.2";
import { entitledPlan } from "../_shared/scan-access.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-supabase-client-platform, x-supabase-client-platform-version, x-supabase-client-runtime, x-supabase-client-runtime-version",
};

// ─── Types ───

interface ExerciseRow {
  id: string; name: string; image_url: string | null;
  muscle_group: string | null; exercise_type: string | null; video_url: string | null;
  movement_pattern: string | null; level: number | null;
  priority: number | null; stimulus_type: string | null;
  load_level: string | null; fatigue_level: string | null;
  recommended_order: number | null;
  skill_tag: string | null; progression_order: number | null;
}

interface PickedExercise {
  exercise_id: string;
  name: string;
  series: number;
  reps: string;
  weight: string;
  rest: string;
  image_url?: string;
  video_url?: string;
  muscle_group?: string | null;
  exercise_type?: string | null;
  movement_pattern?: string;
  priority?: number;
  fatigue_level?: string;
}

interface UserConfig {
  userLevel: number;
  goal: string;
  exerciseType: string; // Gimnasio | Calistenia | Mixto
  intensityLevel: number;
  specificGoal: string;
  /** Lagging groups the user approved from a scan («… · Prioridad: hombros, pecho» in specific_goal). */
  priorityMuscles: string[];
  /** Key lifts the scan recommended; among the same pattern/priority, they win. */
  keyLifts?: string[];
}

interface Rules {
  min_sets_per_session: number;
  max_sets_per_session: number;
  series_p1_min: number; series_p1_max: number;
  series_p2_min: number; series_p2_max: number;
  series_p3_min: number; series_p3_max: number;
  reps_fuerza: string; reps_hipertrofia: string;
  reps_resistencia: string; reps_isometrico: string;
  rest_fuerza: string; rest_hipertrofia: string;
  rest_resistencia: string; rest_isometrico: string;
  max_consecutive_high_fatigue: number;
  max_heavy_hinges: number;
  max_pattern_repeats: number;
  push_pull_max_diff: number;
  max_p2_exercises: number;
  max_p3_exercises: number;
  required_patterns: string[];
  recovery_hours: Record<string, number>;
}

const DEFAULT_RULES: Rules = {
  min_sets_per_session: 12, max_sets_per_session: 20,
  series_p1_min: 3, series_p1_max: 5,
  series_p2_min: 3, series_p2_max: 4,
  series_p3_min: 2, series_p3_max: 3,
  reps_fuerza: "4-8", reps_hipertrofia: "8-15", reps_resistencia: "15-25", reps_isometrico: "20-60s",
  rest_fuerza: "180s", rest_hipertrofia: "90s", rest_resistencia: "45s", rest_isometrico: "60s",
  max_consecutive_high_fatigue: 2, max_heavy_hinges: 1, max_pattern_repeats: 2, push_pull_max_diff: 1,
  max_p2_exercises: 2, max_p3_exercises: 2,
  required_patterns: ["Empuje", "Tirón", "Sentadilla", "Bisagra", "Core"],
  recovery_hours: { Pecho: 48, Espalda: 48, Hombros: 48, Bíceps: 36, Tríceps: 36, Piernas: 72, Glúteos: 48, Core: 24, "Cuerpo completo": 48, Cardio: 24 },
};

// ─── Specific goal → muscle/pattern boosts ───

interface SkillProfile {
  priorityMuscles: string[];
  priorityPatterns: string[];
  extraExercises: number;
  stimulus: string;
  skillTag: string; // matches skill_tag in exercises table
}

function getSkillProfile(specificGoal: string): SkillProfile | null {
  if (!specificGoal) return null;
  const g = specificGoal.toLowerCase();

  if (g.includes("handstand") || g.includes("pino")) {
    return { priorityMuscles: ["Hombros", "Core", "Tríceps"], priorityPatterns: ["Empuje", "Core"], extraExercises: 1, stimulus: "Fuerza", skillTag: "handstand" };
  }
  if (g.includes("muscle up") || g.includes("muscle-up")) {
    return { priorityMuscles: ["Espalda", "Pecho", "Bíceps", "Core"], priorityPatterns: ["Tirón", "Empuje"], extraExercises: 1, stimulus: "Fuerza", skillTag: "muscle_up" };
  }
  if (g.includes("planche")) {
    return { priorityMuscles: ["Hombros", "Pecho", "Core", "Tríceps"], priorityPatterns: ["Empuje", "Core"], extraExercises: 1, stimulus: "Fuerza", skillTag: "planche" };
  }
  if (g.includes("front lever")) {
    return { priorityMuscles: ["Espalda", "Core", "Bíceps"], priorityPatterns: ["Tirón", "Core"], extraExercises: 1, stimulus: "Fuerza", skillTag: "front_lever" };
  }
  if (g.includes("back lever")) {
    return { priorityMuscles: ["Espalda", "Hombros", "Core"], priorityPatterns: ["Tirón", "Core"], extraExercises: 1, stimulus: "Fuerza", skillTag: "back_lever" };
  }
  if (g.includes("human flag") || g.includes("bandera")) {
    return { priorityMuscles: ["Core", "Hombros", "Espalda"], priorityPatterns: ["Core", "Tirón"], extraExercises: 1, stimulus: "Fuerza", skillTag: "human_flag" };
  }
  if (g.includes("pistol squat") || g.includes("sentadilla a una pierna")) {
    return { priorityMuscles: ["Piernas", "Glúteos", "Core"], priorityPatterns: ["Sentadilla", "Core"], extraExercises: 1, stimulus: "Fuerza", skillTag: "pistol_squat" };
  }
  if (g.includes("press banca") || g.includes("bench press")) {
    return { priorityMuscles: ["Pecho", "Tríceps", "Hombros"], priorityPatterns: ["Empuje"], extraExercises: 1, stimulus: "Fuerza", skillTag: "press_banca" };
  }
  if (g.includes("sentadilla") || g.includes("squat")) {
    return { priorityMuscles: ["Piernas", "Glúteos", "Core"], priorityPatterns: ["Sentadilla", "Bisagra"], extraExercises: 1, stimulus: "Fuerza", skillTag: "sentadilla" };
  }
  if (g.includes("peso muerto") || g.includes("deadlift")) {
    return { priorityMuscles: ["Espalda", "Piernas", "Glúteos"], priorityPatterns: ["Bisagra", "Tirón"], extraExercises: 1, stimulus: "Fuerza", skillTag: "peso_muerto" };
  }
  if (g.includes("press militar") || g.includes("overhead press")) {
    return { priorityMuscles: ["Hombros", "Tríceps", "Core"], priorityPatterns: ["Empuje"], extraExercises: 1, stimulus: "Fuerza", skillTag: "press_militar" };
  }
  if (g.includes("dominadas") || g.includes("pull up") || g.includes("pull-up")) {
    return { priorityMuscles: ["Espalda", "Bíceps", "Core"], priorityPatterns: ["Tirón"], extraExercises: 1, stimulus: "Fuerza", skillTag: "dominadas" };
  }
  if (g.includes("l-sit") || g.includes("l sit")) {
    return { priorityMuscles: ["Core", "Hombros", "Tríceps"], priorityPatterns: ["Core", "Empuje"], extraExercises: 1, stimulus: "Fuerza", skillTag: "l_sit" };
  }

  return null;
}

// ─── Rep/series scheme using dynamic rules ───

function getRepScheme(stimulus: string | null, priority: number, rules: Rules): { series: number; reps: string; rest: string } {
  let seriesRange: [number, number];
  switch (priority) {
    case 1: seriesRange = [rules.series_p1_min, rules.series_p1_max]; break;
    case 2: seriesRange = [rules.series_p2_min, rules.series_p2_max]; break;
    case 3: seriesRange = [rules.series_p3_min, rules.series_p3_max]; break;
    default: seriesRange = [rules.series_p2_min, rules.series_p2_max];
  }

  let reps: string;
  let rest: string;
  switch (stimulus) {
    case "Fuerza": reps = rules.reps_fuerza; rest = rules.rest_fuerza; break;
    case "Hipertrofia": reps = rules.reps_hipertrofia; rest = rules.rest_hipertrofia; break;
    case "Resistencia": reps = rules.reps_resistencia; rest = rules.rest_resistencia; break;
    case "Isométrico": reps = rules.reps_isometrico; rest = rules.rest_isometrico; break;
    default: reps = rules.reps_hipertrofia; rest = rules.rest_hipertrofia;
  }

  const series = priority === 1 ? seriesRange[1] : seriesRange[0];
  return { series, reps, rest };
}

// ─── Key lifts from the scan ───

const KEY_LIFT_STOP_WORDS = new Set([
  "con", "sin", "para", "del", "las", "los", "una", "unos", "unas", "por",
  "pesado", "pesada", "ligero", "ligera", "libre", "guiado", "guiada",
  "barra", "mancuerna", "mancuernas", "polea", "maquina", "máquina", "smith",
]);

const normalizeExerciseName = (value: string): string =>
  value
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim();

/**
 * Posición del ejercicio clave del scan al que se parece este nombre
 * (menor = más arriba). Infinity cuando no coincide con ninguno.
 */
function keyLiftRank(name: string, keyLifts: string[]): number {
  if (!keyLifts.length) return Number.POSITIVE_INFINITY;
  const exercise = normalizeExerciseName(name);
  if (!exercise) return Number.POSITIVE_INFINITY;
  for (let i = 0; i < keyLifts.length; i++) {
    const lift = normalizeExerciseName(keyLifts[i]);
    if (!lift) continue;
    if (exercise === lift || exercise.includes(lift) || lift.includes(exercise)) return i;
    const words = lift.split(" ").filter((w) => w.length > 2 && !KEY_LIFT_STOP_WORDS.has(w));
    const hits = words.filter((w) => exercise.includes(w)).length;
    if (words.length && hits >= Math.min(2, words.length)) return i;
  }
  return Number.POSITIVE_INFINITY;
}

// ─── Smart exercise picker ───

function pickExercisesForSession(
  targetMuscles: string[],
  exerciseLib: Record<string, ExerciseRow[]>,
  config: UserConfig,
  rules: Rules,
  skillProfile: SkillProfile | null,
): PickedExercise[] {
  const { userLevel, goal, exerciseType } = config;
  const keyLifts = config.keyLifts ?? [];
  /** Desempate estable: el ejercicio clave del scan antes que otro cualquiera. */
  const byKeyLift = (a: ExerciseRow, b: ExerciseRow) => {
    const aKey = keyLiftRank(a.name, keyLifts);
    const bKey = keyLiftRank(b.name, keyLifts);
    return aKey === bKey ? 0 : aKey < bKey ? -1 : 1;
  };

  // Boost target muscles with skill-specific muscles
  const boostedMuscles = [...targetMuscles];
  if (skillProfile) {
    for (const m of skillProfile.priorityMuscles) {
      if (!boostedMuscles.includes(m)) boostedMuscles.push(m);
    }
  }

  const allAvailable: ExerciseRow[] = [];
  for (const muscle of boostedMuscles) {
    const muscleExercises = exerciseLib[muscle] || [];
    for (const ex of muscleExercises) {
      // Equipment type filtering: strict enforcement
      if (exerciseType === "Gimnasio" && ex.exercise_type === "Calistenia") continue;
      if (exerciseType === "Calistenia" && !isBodyweightOk(ex)) continue;
      // Mixto allows everything
      if ((ex.level ?? 1) > userLevel + 1) continue;
      allAvailable.push(ex);
    }
  }

  if (allAvailable.length === 0) {
    console.log(`[GENERATE-PLAN] No exercises available for muscles: ${boostedMuscles.join(", ")} (type: ${exerciseType})`);
    return [];
  }

  const picked: PickedExercise[] = [];
  const usedIds = new Set<string>();
  const patternCounts: Record<string, number> = {};
  let totalSets = 0;
  let consecutiveHighFatigue = 0;
  let heavyHingeCount = 0;

  // Adjust max pattern repeats for skill-priority patterns
  const effectiveMaxPatternRepeats = (pattern: string) => {
    if (skillProfile?.priorityPatterns.includes(pattern)) {
      return rules.max_pattern_repeats + 1; // allow one extra for skill focus
    }
    return rules.max_pattern_repeats;
  };

  function findBest(pattern: string, targetPriority: number): ExerciseRow | null {
    const candidates = allAvailable
      .filter(ex =>
        ex.movement_pattern === pattern &&
        (ex.priority ?? 2) === targetPriority &&
        !usedIds.has(ex.id)
      )
      .sort((a, b) => {
        // Entre el mismo patrón y prioridad, manda el ejercicio clave del scan.
        const aKey = keyLiftRank(a.name, keyLifts);
        const bKey = keyLiftRank(b.name, keyLifts);
        if (aKey !== bKey) return aKey - bKey;
        // Prefer skill-priority muscles
        if (skillProfile) {
          const aSkill = skillProfile.priorityMuscles.includes(a.muscle_group || "") ? 0 : 1;
          const bSkill = skillProfile.priorityMuscles.includes(b.muscle_group || "") ? 0 : 1;
          if (aSkill !== bSkill) return aSkill - bSkill;
        }
        const aLevelDiff = Math.abs((a.level ?? 1) - userLevel);
        const bLevelDiff = Math.abs((b.level ?? 1) - userLevel);
        if (aLevelDiff !== bLevelDiff) return aLevelDiff - bLevelDiff;
        return (a.recommended_order ?? 2) - (b.recommended_order ?? 2);
      });
    return candidates[0] || null;
  }

  function tryAdd(ex: ExerciseRow, forceStimulus?: string): boolean {
    const pattern = ex.movement_pattern || "Otro";
    const fatigue = ex.fatigue_level || "Media";
    const priority = ex.priority ?? 2;

    if ((patternCounts[pattern] || 0) >= effectiveMaxPatternRepeats(pattern)) return false;
    if (pattern === "Bisagra" && ex.load_level === "Alta" && heavyHingeCount >= rules.max_heavy_hinges) return false;

    const pushCount = patternCounts["Empuje"] || 0;
    const pullCount = patternCounts["Tirón"] || 0;
    if (pattern === "Empuje" && pushCount > pullCount + rules.push_pull_max_diff) return false;
    if (pattern === "Tirón" && pullCount > pushCount + rules.push_pull_max_diff) return false;

    const stimulus = forceStimulus || getEffectiveStimulus(ex.stimulus_type, goal, skillProfile);
    const scheme = getRepScheme(stimulus, priority, rules);

    if (totalSets + scheme.series > rules.max_sets_per_session) return false;

    if (fatigue === "Alta") {
      if (consecutiveHighFatigue >= rules.max_consecutive_high_fatigue) return false;
      consecutiveHighFatigue++;
    } else {
      consecutiveHighFatigue = 0;
    }

    picked.push({
      exercise_id: ex.id,
      name: ex.name,
      series: scheme.series,
      reps: scheme.reps,
      weight: "",
      rest: scheme.rest,
      image_url: ex.image_url || undefined,
      video_url: ex.video_url || undefined,
      muscle_group: ex.muscle_group,
      exercise_type: ex.exercise_type,
      movement_pattern: pattern,
      priority,
      fatigue_level: fatigue,
    });

    usedIds.add(ex.id);
    patternCounts[pattern] = (patternCounts[pattern] || 0) + 1;
    totalSets += scheme.series;
    if (pattern === "Bisagra" && ex.load_level === "Alta") heavyHingeCount++;

    return true;
  }

  // STEP 1: Mandatory base structure
  for (const pattern of rules.required_patterns) {
    const ex = findBest(pattern, 1);
    if (ex) {
      tryAdd(ex);
    } else {
      const fallback = findBest(pattern, 2);
      if (fallback) tryAdd(fallback);
      else console.log(`[GENERATE-PLAN] Missing base exercise for pattern: ${pattern}`);
    }
  }

  // STEP 1.5: Skill-specific extra exercises from priority patterns
  if (skillProfile) {
    for (const pattern of skillProfile.priorityPatterns) {
      if (totalSets >= rules.max_sets_per_session) break;
      const ex = allAvailable
        .filter(e => e.movement_pattern === pattern && !usedIds.has(e.id) && skillProfile.priorityMuscles.includes(e.muscle_group || ""))
        .sort((a, b) => (a.priority ?? 2) - (b.priority ?? 2))[0];
      if (ex) tryAdd(ex, skillProfile.stimulus);
    }
  }

  // STEP 2: Complements
  const maxP2 = rules.max_p2_exercises + (skillProfile?.extraExercises || 0);
  const p2Candidates = allAvailable
    .filter(ex => (ex.priority ?? 2) === 2 && !usedIds.has(ex.id))
    .sort((a, b) => {
      // Prefer skill muscles, then the scan's key lifts
      if (skillProfile) {
        const aSkill = skillProfile.priorityMuscles.includes(a.muscle_group || "") ? 0 : 1;
        const bSkill = skillProfile.priorityMuscles.includes(b.muscle_group || "") ? 0 : 1;
        if (aSkill !== bSkill) return aSkill - bSkill;
      }
      return (a.recommended_order ?? 2) - (b.recommended_order ?? 2) || byKeyLift(a, b);
    });

  let p2Added = 0;
  for (const ex of p2Candidates) {
    if (p2Added >= maxP2 || totalSets >= rules.max_sets_per_session) break;
    if (tryAdd(ex)) p2Added++;
  }

  const p3Candidates = allAvailable
    .filter(ex => (ex.priority ?? 2) === 3 && !usedIds.has(ex.id))
    .sort((a, b) => (a.recommended_order ?? 2) - (b.recommended_order ?? 2) || byKeyLift(a, b));

  let p3Added = 0;
  for (const ex of p3Candidates) {
    if (p3Added >= rules.max_p3_exercises || totalSets >= rules.max_sets_per_session) break;
    if (tryAdd(ex)) p3Added++;
  }

  // STEP 3: Fill to minimum volume
  if (totalSets < rules.min_sets_per_session) {
    const remaining = allAvailable
      .filter(ex => !usedIds.has(ex.id))
      .sort((a, b) => (a.priority ?? 2) - (b.priority ?? 2) || byKeyLift(a, b));
    for (const ex of remaining) {
      if (totalSets >= rules.min_sets_per_session) break;
      tryAdd(ex);
    }
  }

  // STEP 3.5: Garantizar mínimo de ejercicios (al menos 4 por sesión).
  // Si las reglas estrictas dejaron pocos, rellenamos sin restricciones.
  const MIN_EXERCISES = 4;
  if (picked.length < MIN_EXERCISES) {
    const remaining = allAvailable
      .filter(ex => !usedIds.has(ex.id))
      .sort((a, b) => (a.priority ?? 2) - (b.priority ?? 2) || byKeyLift(a, b));
    for (const ex of remaining) {
      if (picked.length >= MIN_EXERCISES) break;
      const stimulus = getEffectiveStimulus(ex.stimulus_type, goal, skillProfile);
      const scheme = getRepScheme(stimulus, ex.priority ?? 2, rules);
      picked.push({
        exercise_id: ex.id,
        name: ex.name,
        series: scheme.series,
        reps: scheme.reps,
        weight: "",
        rest: scheme.rest,
        image_url: ex.image_url || undefined,
        video_url: ex.video_url || undefined,
        muscle_group: ex.muscle_group,
        exercise_type: ex.exercise_type,
        movement_pattern: ex.movement_pattern || "Otro",
        priority: ex.priority ?? 2,
        fatigue_level: ex.fatigue_level || "Media",
      });
      usedIds.add(ex.id);
    }
  }

  // STEP 3.6: Si AÚN no hay ejercicios (muscle library casi vacía),
  // tomar cualquier cosa de la lib filtrada por equipamiento.
  if (picked.length === 0) {
    console.log(`[GENERATE-PLAN] FALLBACK: no exercises matched. Using any available.`);
    const fallback = Object.values(exerciseLib).flat()
      .filter(ex => {
        if (exerciseType === "Gimnasio" && ex.exercise_type === "Calistenia") return false;
        if (exerciseType === "Calistenia" && !isBodyweightOk(ex)) return false;
        return true;
      })
      .slice(0, MIN_EXERCISES);
    for (const ex of fallback) {
      const scheme = getRepScheme("Hipertrofia", 2, rules);
      picked.push({
        exercise_id: ex.id,
        name: ex.name,
        series: scheme.series,
        reps: scheme.reps,
        weight: "",
        rest: scheme.rest,
        image_url: ex.image_url || undefined,
        movement_pattern: ex.movement_pattern || "Otro",
        priority: 2,
        fatigue_level: ex.fatigue_level || "Media",
      });
    }
  }

  // STEP 3.7: Scan priority. Once the normal session is built, add one exercise for each lagging
  // group this session trains (arms count on their related days: biceps with back, triceps with
  // chest). Room comes first from base series of non-priority groups (down to the P1 minimum), then
  // from secondary exercises of groups that keep another one, never the session's only push or
  // pull. A dry run decides first, so a session is left untouched when the extra does not fit.
  // Nothing here runs when the user has no priority, so those plans stay exactly as before.
  const RELATED_TARGET: Record<string, string> = { "Bíceps": "Espalda", "Tríceps": "Pecho", "Glúteos": "Piernas" };
  const allPriority = config.priorityMuscles ?? [];
  const sessionPriority = allPriority.filter((m) =>
    targetMuscles.includes(m) || (RELATED_TARGET[m] !== undefined && targetMuscles.includes(RELATED_TARGET[m])));

  function makeRoom(need: number, keep: string[]): boolean {
    let over = totalSets + need - rules.max_sets_per_session;
    if (over <= 0) return true;
    // One set at a time across the non-priority base lifts, so no single lift takes the whole cut.
    const eligible = picked.filter((p) => (p.priority ?? 2) === 1 && !keep.includes(p.muscle_group || "") && p.series > rules.series_p1_min);
    const cuts = new Map<PickedExercise, number>();
    for (let progressed = true; over > 0 && progressed;) {
      progressed = false;
      for (const p of eligible) {
        if (over <= 0) break;
        const cut = cuts.get(p) ?? 0;
        if (p.series - cut <= rules.series_p1_min) continue;
        cuts.set(p, cut + 1);
        over -= 1;
        progressed = true;
      }
    }
    const groups: Record<string, number> = {};
    const patterns: Record<string, number> = {};
    for (const p of picked) {
      groups[p.muscle_group || ""] = (groups[p.muscle_group || ""] || 0) + 1;
      patterns[p.movement_pattern || "Otro"] = (patterns[p.movement_pattern || "Otro"] || 0) + 1;
    }
    const drops: PickedExercise[] = [];
    for (const level of [3, 2]) {
      for (let i = picked.length - 1; i >= 0 && over > 0; i--) {
        const p = picked[i];
        const group = p.muscle_group || "";
        const pattern = p.movement_pattern || "Otro";
        if ((p.priority ?? 2) !== level || keep.includes(group) || groups[group] < 2) continue;
        // Never the session's only push, pull or required pattern.
        if ((pattern === "Empuje" || pattern === "Tirón" || rules.required_patterns.includes(pattern)) && patterns[pattern] < 2) continue;
        drops.push(p);
        groups[group] -= 1;
        patterns[pattern] -= 1;
        over -= p.series;
      }
    }
    if (over > 0) return false;
    // A drop can free more than needed: give the surplus back to the cuts.
    for (const p of [...cuts.keys()].reverse()) {
      if (over >= 0) break;
      const back = Math.min(cuts.get(p) ?? 0, -over);
      cuts.set(p, (cuts.get(p) ?? 0) - back);
      over += back;
    }
    for (const [p, cut] of cuts) {
      p.series -= cut;
      totalSets -= cut;
    }
    for (const p of drops) {
      picked.splice(picked.indexOf(p), 1);
      usedIds.delete(p.exercise_id);
      const pattern = p.movement_pattern || "Otro";
      patternCounts[pattern] = Math.max(0, (patternCounts[pattern] || 0) - 1);
      totalSets -= p.series;
    }
    return true;
  }

  if (sessionPriority.length) {
    // STEP 3.5/3.6 add exercises without counting them: recount before measuring room.
    totalSets = picked.reduce((n, p) => n + p.series, 0);
    for (const key of Object.keys(patternCounts)) delete patternCounts[key];
    for (const p of picked) patternCounts[p.movement_pattern || "Otro"] = (patternCounts[p.movement_pattern || "Otro"] || 0) + 1;
  }
  const extraOrder: Record<number, number> = { 2: 0, 1: 1, 3: 2 }; // a complement first, then a base lift, then an accessory
  const unbalances = (pattern: string) => {
    const push = (patternCounts["Empuje"] || 0) + (pattern === "Empuje" ? 1 : 0);
    const pull = (patternCounts["Tirón"] || 0) + (pattern === "Tirón" ? 1 : 0);
    return Math.abs(push - pull) > rules.push_pull_max_diff ? 1 : 0;
  };
  for (const muscle of sessionPriority) {
    const candidates = (exerciseLib[muscle] || [])
      .filter((ex) => !usedIds.has(ex.id))
      .filter((ex) => !(exerciseType === "Gimnasio" && ex.exercise_type === "Calistenia"))
      .filter((ex) => !(exerciseType === "Calistenia" && !isBodyweightOk(ex)))
      .filter((ex) => (ex.level ?? 1) <= userLevel + 1)
      .filter((ex) => !(ex.movement_pattern === "Bisagra" && ex.load_level === "Alta" && heavyHingeCount >= rules.max_heavy_hinges))
      // Skill progressions are injected later; do not pick them twice.
      .filter((ex) => !(skillProfile?.skillTag && ex.skill_tag === skillProfile.skillTag && ex.progression_order !== null))
      .sort((a, b) =>
        unbalances(a.movement_pattern || "Otro") - unbalances(b.movement_pattern || "Otro")
        || (extraOrder[a.priority ?? 2] ?? 1) - (extraOrder[b.priority ?? 2] ?? 1)
        || Math.abs((a.level ?? 1) - userLevel) - Math.abs((b.level ?? 1) - userLevel)
        || (a.recommended_order ?? 2) - (b.recommended_order ?? 2));
    for (const ex of candidates) {
      const pattern = ex.movement_pattern || "Otro";
      const scheme = getRepScheme(getEffectiveStimulus(ex.stimulus_type, goal, skillProfile), ex.priority ?? 2, rules);
      // A base lift as the extra takes the P1 minimum: it adds volume without crowding out the day.
      const series = (ex.priority ?? 2) === 1 ? rules.series_p1_min : scheme.series;
      if (!makeRoom(series, allPriority)) continue;
      picked.push({
        exercise_id: ex.id,
        name: ex.name,
        series,
        reps: scheme.reps,
        weight: "",
        rest: scheme.rest,
        image_url: ex.image_url || undefined,
        video_url: ex.video_url || undefined,
        muscle_group: ex.muscle_group,
        exercise_type: ex.exercise_type,
        movement_pattern: pattern,
        priority: ex.priority ?? 2,
        fatigue_level: ex.fatigue_level || "Media",
      });
      usedIds.add(ex.id);
      patternCounts[pattern] = (patternCounts[pattern] || 0) + 1;
      totalSets += series;
      if (pattern === "Bisagra" && ex.load_level === "Alta") heavyHingeCount++;
      break;
    }
  }

  // STEP 4: Sort
  picked.sort((a, b) => {
    const orderA = getOrder(a, allAvailable);
    const orderB = getOrder(b, allAvailable);
    if (orderA !== orderB) return orderA - orderB;
    if ((a.priority ?? 2) !== (b.priority ?? 2)) return (a.priority ?? 2) - (b.priority ?? 2);
    const fatigueOrder: Record<string, number> = { Baja: 1, Media: 2, Alta: 3 };
    return (fatigueOrder[a.fatigue_level || "Media"] || 2) - (fatigueOrder[b.fatigue_level || "Media"] || 2);
  });

  const final = enforceConsecutiveFatigueRule(picked, rules.max_consecutive_high_fatigue);

  console.log(`[GENERATE-PLAN] Session: ${final.length} exercises, ${totalSets} total sets`);
  return final;
}

function getOrder(ex: PickedExercise, lib: ExerciseRow[]): number {
  const found = lib.find(e => e.id === ex.exercise_id);
  return found?.recommended_order ?? 2;
}

function enforceConsecutiveFatigueRule(exercises: PickedExercise[], maxConsecutive: number): PickedExercise[] {
  const result = [...exercises];
  let changed = true;
  let iterations = 0;
  while (changed && iterations < 10) {
    changed = false;
    iterations++;
    for (let i = maxConsecutive; i < result.length; i++) {
      const allHigh = Array.from({ length: maxConsecutive + 1 }, (_, k) => result[i - k]?.fatigue_level === "Alta").every(Boolean);
      if (allHigh) {
        for (let j = i + 1; j < result.length; j++) {
          if (result[j].fatigue_level !== "Alta") {
            [result[i], result[j]] = [result[j], result[i]];
            changed = true;
            break;
          }
        }
      }
    }
  }
  return result;
}

function getEffectiveStimulus(exerciseStimulus: string | null, goal: string, skillProfile: SkillProfile | null): string {
  if (exerciseStimulus) return exerciseStimulus;
  // If user has a skill goal, bias towards strength for compound movements
  if (skillProfile) return skillProfile.stimulus;
  switch (goal) {
    case "gain_muscle": return "Hipertrofia";
    case "lose_weight": return "Resistencia";
    case "recomp": return "Hipertrofia";
    case "improve_endurance": return "Resistencia";
    case "skill_based": return "Fuerza";
    default: return "Hipertrofia";
  }
}

// ─── Nutrition helpers ───
// La fórmula de macros vive en _shared/nutrition.ts: generate-plan,
// sync-nutrition-macros y auto-tasks calculan exactamente lo mismo. Aquí solo
// queda el banco de comidas de respaldo (la IA lo sustituye cuando puede).

// Banco de comidas por dieta + goal
function getMeals(goal: string, diet: DietType, allergies?: string | null) {
  const a = (allergies || "").toLowerCase();
  const noNuts = a.includes("frutos secos") || a.includes("nuez") || a.includes("almendr");
  const noEggs = a.includes("huevo");
  const noFish = a.includes("pescado") || a.includes("marisco");

  type Meal = { name: string; description: string };

  const banks: Record<DietType, Meal[]> = {
    estandar: [
      { name: "Desayuno", description: "Avena con plátano, frutos rojos y batido de proteínas" },
      { name: "Media mañana", description: "Yogur griego con nueces y miel" },
      { name: "Almuerzo", description: "Pollo a la plancha con arroz integral y verduras salteadas" },
      { name: "Merienda", description: "Tostada integral con aguacate y huevo duro" },
      { name: "Cena", description: "Salmón al horno con patata y ensalada variada" },
    ],
    paleo: [
      { name: "Desayuno", description: "Tortilla de 3 huevos con espinacas, aguacate y arándanos" },
      { name: "Media mañana", description: "Puñado de almendras y manzana" },
      { name: "Almuerzo", description: "Solomillo de ternera con boniato asado y brócoli salteado" },
      { name: "Merienda", description: "Pechuga de pavo natural con zanahoria y nueces" },
      { name: "Cena", description: "Salmón salvaje al horno con calabacín y espárragos" },
    ],
    keto: [
      { name: "Desayuno", description: "Huevos revueltos con bacon, aguacate y queso curado" },
      { name: "Media mañana", description: "Nueces de macadamia y queso brie" },
      { name: "Almuerzo", description: "Entrecot con mantequilla, espinacas a la crema y aguacate" },
      { name: "Merienda", description: "Yogur griego entero con semillas de chía y mantequilla de almendra" },
      { name: "Cena", description: "Salmón con mantequilla de hierbas y ensalada de aguacate y aceitunas" },
    ],
    vegana: [
      { name: "Desayuno", description: "Porridge de avena con leche de soja, plátano y mantequilla de cacahuete" },
      { name: "Media mañana", description: "Hummus con palitos de zanahoria y tortitas de arroz" },
      { name: "Almuerzo", description: "Bowl de quinoa, garbanzos, aguacate, kale y tahini" },
      { name: "Merienda", description: "Batido de proteína vegetal con plátano, avena y frutos rojos" },
      { name: "Cena", description: "Tofu marinado al wok con verduras y arroz integral" },
    ],
    vegetariana: [
      { name: "Desayuno", description: "Tostadas integrales con huevo poché, aguacate y tomate" },
      { name: "Media mañana", description: "Yogur griego con granola y miel" },
      { name: "Almuerzo", description: "Pasta integral con lentejas, espinacas y queso parmesano" },
      { name: "Merienda", description: "Requesón con frutos rojos y nueces" },
      { name: "Cena", description: "Tortilla de patata con ensalada mixta y pan integral" },
    ],
    mediterranea: [
      { name: "Desayuno", description: "Tostada de pan integral con tomate, AOVE y jamón ibérico" },
      { name: "Media mañana", description: "Yogur natural con nueces y miel" },
      { name: "Almuerzo", description: "Lentejas estofadas con verduras y aceite de oliva" },
      { name: "Merienda", description: "Fruta de temporada y un puñado de almendras" },
      { name: "Cena", description: "Pescado al horno con verduras asadas y ensalada" },
    ],
    sin_gluten: [
      { name: "Desayuno", description: "Tortitas de avena sin gluten con plátano y proteína" },
      { name: "Media mañana", description: "Yogur griego con frutos rojos y semillas" },
      { name: "Almuerzo", description: "Pollo con quinoa, aguacate y verduras al vapor" },
      { name: "Merienda", description: "Hummus con crudités y tortitas de arroz" },
      { name: "Cena", description: "Salmón con boniato y ensalada verde" },
    ],
    sin_lactosa: [
      { name: "Desayuno", description: "Avena con bebida de almendra, plátano y proteína vegetal" },
      { name: "Media mañana", description: "Frutos secos y manzana" },
      { name: "Almuerzo", description: "Pollo a la plancha con arroz integral y verduras salteadas" },
      { name: "Merienda", description: "Tostada integral con aguacate y atún" },
      { name: "Cena", description: "Pescado blanco al horno con patata y ensalada" },
    ],
  };

  let meals: Meal[] = [...banks[diet]];

  // Goal extras
  if (goal === "gain_muscle" || goal === "skill_based") {
    const isVegan = diet === "vegana";
    meals.push({
      name: "Pre-entreno",
      description: isVegan
        ? "Plátano con mantequilla de cacahuete y pan integral"
        : "Plátano con mantequilla de cacahuete y pan integral",
    });
    meals.push({
      name: "Post-entreno",
      description: isVegan
        ? "Batido de proteína vegetal con avena, plátano y bebida de soja"
        : "Batido de proteínas con avena y frutos rojos",
    });
  }
  if (goal === "lose_weight") {
    // Cena más ligera adaptada por dieta
    const lighter: Record<DietType, string> = {
      estandar: "Pechuga de pavo con ensalada verde y vinagreta ligera",
      paleo: "Pollo asado con ensalada de hojas verdes, aguacate y AOVE",
      keto: "Pollo con espinacas salteadas en mantequilla y aguacate",
      vegana: "Tofu salteado con kale, brócoli y semillas de sésamo",
      vegetariana: "Tortilla francesa con espinacas y ensalada verde",
      mediterranea: "Pescado blanco a la plancha con verduras al horno",
      sin_gluten: "Pavo con ensalada verde y aguacate",
      sin_lactosa: "Pavo con ensalada verde y aguacate",
    };
    const cenaIdx = meals.findIndex(m => m.name === "Cena");
    if (cenaIdx >= 0) meals[cenaIdx] = { name: "Cena", description: lighter[diet] };
  }

  // Filtrado por alergias (simple heurística)
  if (noNuts) meals = meals.map(m => ({ ...m, description: m.description.replace(/(nueces|almendras|cacahuete|frutos secos|macadamia)/gi, "semillas") }));
  if (noEggs) meals = meals.map(m => ({ ...m, description: m.description.replace(/(huevo[s]?|tortilla|tortilla francesa)/gi, "tofu revuelto") }));
  if (noFish) meals = meals.map(m => ({ ...m, description: m.description.replace(/(salmón|pescado blanco|atún|marisco)/gi, "pollo") }));

  return meals;
}

// ─── Gym split ───

interface RoutineDay { name: string; muscles: string[]; }

function getGymSplit(daysAvailable: number, skillProfile: SkillProfile | null): RoutineDay[] {
  const baseSplit = (() => {
    if (daysAvailable >= 6) return [
      { name: "Push A", muscles: ["Pecho", "Hombros", "Tríceps", "Serrato"] },
      { name: "Pull A", muscles: ["Espalda", "Bíceps", "Romboides", "Trapecios"] },
      { name: "Legs A", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Gemelos"] },
      { name: "Push B", muscles: ["Pecho", "Hombros", "Tríceps"] },
      { name: "Pull B", muscles: ["Espalda", "Bíceps", "Lumbares", "Antebrazos"] },
      { name: "Legs B", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Aductores", "Abductores", "Core"] },
    ];
    if (daysAvailable >= 4) return [
      { name: "Upper A", muscles: ["Pecho", "Espalda", "Hombros", "Romboides"] },
      { name: "Lower A", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Gemelos", "Core"] },
      { name: "Upper B", muscles: ["Pecho", "Espalda", "Bíceps", "Tríceps", "Trapecios"] },
      { name: "Lower B", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Aductores", "Abductores", "Core"] },
    ];
    if (daysAvailable >= 3) return [
      { name: "Full Body A", muscles: ["Pecho", "Espalda", "Piernas", "Gemelos"] },
      { name: "Full Body B", muscles: ["Hombros", "Piernas", "Core"] },
      { name: "Full Body C", muscles: ["Espalda", "Pecho", "Glúteos", "Isquiotibiales"] },
    ];
    return [
      { name: "Full Body A", muscles: ["Pecho", "Espalda", "Piernas", "Core"] },
      { name: "Full Body B", muscles: ["Hombros", "Piernas", "Glúteos", "Isquiotibiales", "Core"] },
    ];
  })();

  // If skill profile, ensure priority muscles appear in the split
  if (skillProfile) {
    for (const day of baseSplit) {
      for (const m of skillProfile.priorityMuscles) {
        if (!day.muscles.includes(m)) {
          // Add skill muscles to days that have related patterns
          const hasRelated = day.muscles.some(dm => 
            (dm === "Pecho" && m === "Tríceps") ||
            (dm === "Espalda" && m === "Bíceps") ||
            (dm === "Hombros" && (m === "Core" || m === "Tríceps")) ||
            (dm === "Piernas" && (m === "Glúteos" || m === "Core"))
          );
          if (hasRelated && !day.muscles.includes(m)) {
            day.muscles.push(m);
          }
        }
      }
    }
  }

  return baseSplit;
}

// ─── Build weekly plan ───

const DAYS = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"];

function buildWeeklyPlan(
  gymSplit: RoutineDay[], sports: string[], daysAvailable: number,
  config: UserConfig,
  exerciseLib: Record<string, ExerciseRow[]>,
  rules: Rules,
  skillProfile: SkillProfile | null,
  // Días concretos que eligió (0 = lunes … 6 = domingo). Sin ellos, desde el lunes como antes.
  allowedDays: number[] = [],
) {
  const plan: Array<Omit<DayPlan, "exercises"> & { exercises?: Array<Omit<GymExerciseEntry, "reps"> & { reps: string }> }> = [];
  const trainedMuscles: Record<string, number> = {};
  let gymDayIdx = 0;
  const sportDays: number[] = [];
  const hasSports = sports.length > 0;
  const gymDays = hasSports ? Math.max(Math.ceil(daysAvailable * 0.6), gymSplit.length) : daysAvailable;
  const sportDayCount = hasSports ? Math.max(1, daysAvailable - gymDays) : 0;

  const order = allowedDays.length > 0 ? allowedDays : [0, 1, 2, 3, 4, 5, 6];
  for (const dayIdx of order) {
    if (plan.length >= daysAvailable) break;
    if (gymDayIdx < gymSplit.length && gymDayIdx < gymDays) {
      const routine = gymSplit[gymDayIdx];
      const canTrain = routine.muscles.every((m) => {
        const lastDay = trainedMuscles[m];
        if (lastDay === undefined) return true;
        const recoveryNeeded = rules.recovery_hours[m] || 48;
        return (dayIdx - lastDay) * 24 >= recoveryNeeded;
      });

      if (canTrain) {
        const exercises = pickExercisesForSession(routine.muscles, exerciseLib, config, rules, skillProfile);
        plan.push({
          day: DAYS[dayIdx], type: "gimnasio",
          routine_name: routine.name, muscle_focus: routine.muscles.join(" · "),
          exercises: exercises.map(({ movement_pattern, priority, fatigue_level, ...rest }) => rest),
        });
        for (const m of routine.muscles) trainedMuscles[m] = dayIdx;
        gymDayIdx++;
        continue;
      }
    }

    if (sportDays.length < sportDayCount && hasSports) {
      const sport = sports[sportDays.length % sports.length];
      plan.push({
        day: DAYS[dayIdx], type: "actividad", sport,
        intensity: config.intensityLevel >= 7 ? "Alta" : config.intensityLevel >= 4 ? "Media" : "Baja",
        duration: config.intensityLevel >= 7 ? "60min" : "45min",
      });
      sportDays.push(dayIdx);
      continue;
    }

    if (gymDayIdx < gymSplit.length) {
      const routine = gymSplit[gymDayIdx];
      const exercises = pickExercisesForSession(routine.muscles, exerciseLib, config, rules, skillProfile);
      plan.push({
        day: DAYS[dayIdx], type: "gimnasio",
        routine_name: routine.name, muscle_focus: routine.muscles.join(" · "),
        exercises: exercises.map(({ movement_pattern, priority, fatigue_level, ...rest }) => rest),
      });
      for (const m of routine.muscles) trainedMuscles[m] = dayIdx;
      gymDayIdx++;
    }
  }
  return plan;
}

// ─── Intensity to level ───

function intensityToLevel(intensity: number): number {
  if (intensity >= 8) return 3;
  if (intensity >= 5) return 2;
  return 1;
}

// ─── Serve ───

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } }
  );

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("No authorization header");
    const token = authHeader.replace("Bearer ", "");
    const { data: userData, error: userError } = await supabase.auth.getUser(token);
    if (userError) throw new Error(`Auth error: ${userError.message}`);
    const user = userData.user;
    if (!user) throw new Error("Not authenticated");

    let targetUserId = user.id;
    let force = false;
    // Lo que el scan puede mover del plan (proteína, calorías, ejercicios clave).
    let scanProtocol: ScanProtocolPlan | null = null;
    try {
      const body = await req.json();
      force = body?.force === true;
      scanProtocol = parseScanProtocol(body?.scan_protocol);
      // Los UUID llegan a veces en mayúsculas (Swift): se comparan sin distinguir.
      if (typeof body?.user_id === "string") body.user_id = body.user_id.toLowerCase();
      if (body.user_id && body.user_id !== user.id) {
        const [{ data: isAdmin }, { data: isTrainer }] = await Promise.all([
          supabase.rpc("has_role", { _user_id: user.id, _role: "admin" }),
          supabase.rpc("is_trainer_of", { _trainer_id: user.id, _user_id: body.user_id }),
        ]);
        if (!isAdmin && !isTrainer) throw new Error("Forbidden: cannot generate a plan for another user");
        targetUserId = body.user_id;
      }
    } catch (e) {
      if (e instanceof Error && e.message.startsWith("Forbidden")) throw e;
      /* no body */
    }

    const { data: billing, error: billingError } = await supabase.from("profiles")
      .select("payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id")
      .eq("user_id", targetUserId).single();
    if (billingError) throw billingError;
    // Plus/Coach también si solo consta en `entitlements` (concedido desde Admin u otra fuente).
    const granted = hasCoaching(billing) ? null : await entitledPlan(supabase, targetUserId);
    const paidCoaching = hasCoaching(billing) || granted !== null;
    const consumerPlan = granted ?? getConsumerPlan(billing);
    const { data: freeCampaign } = await supabase.rpc("get_free_campaign");
    const includeNutrition = resolveFeatures(consumerPlan, [], false, freeCampaign === true).has("nutritionPlan");
    // An admin regenerating their own plan skips the plan limits so every flow can be tested.
    const { data: callerIsAdmin } = await supabase.rpc("has_role", { _user_id: user.id, _role: "admin" });
    const adminSelf = !!callerIsAdmin; // admins may regenerate any user (support fixes)
    // Only Coach has a human reviewer; Plus is self-service and regenerates its own plan.
    if (consumerPlan === "coach" && targetUserId === user.id && !callerIsAdmin) {
      return new Response(JSON.stringify({ error: "Tu entrenador prepara y revisa tu plan." }), {
        status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    // Plan actual. Las rutinas del usuario (`custom: true`) nunca se pierden ni se reescriben, ni con
    // `force`: el piloto automático solo rehace sus propias sesiones, en las claves libres
    // (`_shared/planMerge.ts`). La respuesta dice cuántas respetó (`kept_custom`).
    const readPlan = async () => {
      const { data, error } = await supabase.from("training_plan").select("id, workouts_json")
        .eq("user_id", targetUserId).maybeSingle();
      if (error) throw error;
      return { exists: !!data, days: Array.isArray(data?.workouts_json) ? (data!.workouts_json as unknown[]) : [] };
    };
    const currentPlan = await readPlan();
    const existingResponse = (days: readonly unknown[]) => new Response(
      JSON.stringify({ success: true, existing: true, kept_custom: customDays(days).length }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );

    if (!paidCoaching && !adminSelf) {
      // Free accounts get one initial routine from the autopilot. Repeated requests preserve it and
      // its logs. A plan with no autopilot session yet (empty, or only the user's own routines) still
      // gets it, prepared around those routines.
      if (currentPlan.exists && hasAutopilotSessions(currentPlan.days)) {
        const { error: readyError } = await supabase.from("profiles").update({ plan_status: "plan_ready" }).eq("user_id", targetUserId);
        if (readyError) throw readyError;
        return existingResponse(currentPlan.days);
      }
    }
    if (force) console.log("[GENERATE-PLAN] force: only the autopilot's own sessions are redone; the user's routines stay");

    // Fetch rules, onboarding, user_schedule AND scan data in parallel
    const [onbResult, rulesResult, scheduleResult, scanResult] = await Promise.all([
      supabase.from("onboarding").select("*").eq("user_id", targetUserId).single(),
      supabase.from("training_rules").select("*").limit(1).single(),
      supabase.from("user_schedule").select("gym_slots").eq("user_id", targetUserId).maybeSingle(),
      supabase.from("physique_analysis").select("body_composition, created_at").eq("user_id", targetUserId).order("created_at", { ascending: false }).limit(1).maybeSingle(),
    ]);

    // Sin cuestionario completo, perfil equilibrado de respaldo: nunca dejar al usuario sin rutina.
    const onb = onbResult.data ?? {
      user_id: targetUserId, weight: null, gender: null, goal: "general_health", specific_goal: "",
      sports: "", availability: { days: 3, training_days: [1, 3, 5] }, intensity_level: 5, equipment_type: "Mixto",
      primary_focus: "mixto", nutrition_preferences: "", allergies: "",
    };
    if (!onbResult.data) console.log(`[GENERATE-PLAN] No onboarding for ${targetUserId}; using fallback profile`);

    // Extract scan data if available (PRIORITIZE SCAN FOR WEIGHT ESTIMATION)
    const scanData = scanResult.data?.body_composition 
      ? (typeof scanResult.data.body_composition === "object" && scanResult.data.body_composition !== null
          ? scanResult.data.body_composition as { lean_mass_kg?: number; weight_kg?: number; body_fat_pct?: number }
          : null)
      : null;
    
    if (scanData) {
      console.log(`[GENERATE-PLAN] Scan data found: lean_mass=${scanData.lean_mass_kg}kg, weight=${scanData.weight_kg}kg, bf=${scanData.body_fat_pct}%`);
    } else {
      console.log(`[GENERATE-PLAN] No scan data available, will use onboarding weight as fallback`);
    }

    const userWeightData = {
      weight: onb.weight,
      gender: onb.gender,
    };

    // Build rules object — fallback to defaults if no row
    let rules: Rules = DEFAULT_RULES;
    if (rulesResult.data) {
      const r = rulesResult.data;
      rules = {
        min_sets_per_session: r.min_sets_per_session ?? DEFAULT_RULES.min_sets_per_session,
        max_sets_per_session: r.max_sets_per_session ?? DEFAULT_RULES.max_sets_per_session,
        series_p1_min: r.series_p1_min ?? DEFAULT_RULES.series_p1_min,
        series_p1_max: r.series_p1_max ?? DEFAULT_RULES.series_p1_max,
        series_p2_min: r.series_p2_min ?? DEFAULT_RULES.series_p2_min,
        series_p2_max: r.series_p2_max ?? DEFAULT_RULES.series_p2_max,
        series_p3_min: r.series_p3_min ?? DEFAULT_RULES.series_p3_min,
        series_p3_max: r.series_p3_max ?? DEFAULT_RULES.series_p3_max,
        reps_fuerza: r.reps_fuerza ?? DEFAULT_RULES.reps_fuerza,
        reps_hipertrofia: r.reps_hipertrofia ?? DEFAULT_RULES.reps_hipertrofia,
        reps_resistencia: r.reps_resistencia ?? DEFAULT_RULES.reps_resistencia,
        reps_isometrico: r.reps_isometrico ?? DEFAULT_RULES.reps_isometrico,
        rest_fuerza: r.rest_fuerza ?? DEFAULT_RULES.rest_fuerza,
        rest_hipertrofia: r.rest_hipertrofia ?? DEFAULT_RULES.rest_hipertrofia,
        rest_resistencia: r.rest_resistencia ?? DEFAULT_RULES.rest_resistencia,
        rest_isometrico: r.rest_isometrico ?? DEFAULT_RULES.rest_isometrico,
        max_consecutive_high_fatigue: r.max_consecutive_high_fatigue ?? DEFAULT_RULES.max_consecutive_high_fatigue,
        max_heavy_hinges: r.max_heavy_hinges ?? DEFAULT_RULES.max_heavy_hinges,
        max_pattern_repeats: r.max_pattern_repeats ?? DEFAULT_RULES.max_pattern_repeats,
        push_pull_max_diff: r.push_pull_max_diff ?? DEFAULT_RULES.push_pull_max_diff,
        max_p2_exercises: r.max_p2_exercises ?? DEFAULT_RULES.max_p2_exercises,
        max_p3_exercises: r.max_p3_exercises ?? DEFAULT_RULES.max_p3_exercises,
        required_patterns: Array.isArray(r.required_patterns) ? r.required_patterns as string[] : DEFAULT_RULES.required_patterns,
        recovery_hours: typeof r.recovery_hours === "object" && r.recovery_hours !== null ? r.recovery_hours as Record<string, number> : DEFAULT_RULES.recovery_hours,
      };
    }
    console.log(`[GENERATE-PLAN] Rules loaded: min=${rules.min_sets_per_session} max=${rules.max_sets_per_session} patterns=${rules.required_patterns.join(",")}`);

    const weight = parseBodyWeight(onb.weight);
    const goal = onb.goal || "general_health";
    const specificGoal = onb.specific_goal || "";
    const sports = onb.sports ? onb.sports.split(",").map((s: string) => s.trim()).filter(Boolean) : [];
    // Prefer real weekly schedule (gym_slots) over onboarding availability when present
    const gymSlots = Array.isArray(scheduleResult.data?.gym_slots)
      ? (scheduleResult.data!.gym_slots as Array<{ day: number; start: string; duration: number }>)
      : [];
    console.log(`[GENERATE-PLAN] onb.availability raw:`, onb.availability);
    // Los días concretos que eligió (horario real o cuestionario; 0 = domingo como getDay)
    // mandan: antes solo se usaba cuántos eran y el plan empezaba siempre el lunes.
    const toDayIdx = (d: unknown) => {
      const n = typeof d === "number" ? d : typeof d === "string" && d.trim() !== "" ? Number(d) : NaN;
      return Number.isInteger(n) && n >= 0 && n <= 6 ? (n + 6) % 7 : null;
    };
    const availabilityObj: Record<string, unknown> = typeof onb.availability === "object" && onb.availability !== null ? jsonObject(onb.availability) : {};
    const pickedDays: unknown[] = gymSlots.length > 0
      ? gymSlots.map((slot) => slot.day)
      : Array.isArray(availabilityObj.training_days) ? availabilityObj.training_days : [];
    const chosenDays = [...new Set(pickedDays.map(toDayIdx).filter((d): d is number => d !== null))].sort((a, b) => a - b);
    const scheduleDays = gymSlots.length > 0 ? gymSlots.length : null;
    const daysAvailable = chosenDays.length > 0 ? chosenDays.length : scheduleDays ?? parseInt(
      typeof onb.availability === "object" && onb.availability !== null
        ? String(availabilityObj.days || "4") : "4"
    );
    console.log(`[GENERATE-PLAN] chosen weekdays (0 = lunes): ${chosenDays.join(",") || "none"}`);
    console.log(`[GENERATE-PLAN] daysAvailable computed: ${daysAvailable} (scheduleDays: ${scheduleDays})`);
    if (scheduleDays) {
      console.log(`[GENERATE-PLAN] Using user_schedule: ${scheduleDays} gym slots/week`);
    }
    const intensityLevel = onb.intensity_level || 5;
    const userLevel = intensityToLevel(intensityLevel);
    let equipmentType = onb.equipment_type || "Mixto";

    // ── Primary focus override (gimnasio | calistenia | mixto) ──
    const primaryFocus = onb.primary_focus || "mixto";
    if (primaryFocus === "gimnasio") equipmentType = "Gimnasio";
    else if (primaryFocus === "calistenia") equipmentType = "Calistenia";

    // ── Travel mode: override equipment if active ──
    const { data: profileForTravel } = await supabase
      .from("profiles")
      .select("travel_mode_until, travel_equipment")
      .eq("user_id", targetUserId)
      .single();
    const travelActive = profileForTravel?.travel_mode_until
      && new Date(profileForTravel.travel_mode_until) >= new Date(new Date().toDateString());
    if (travelActive) {
      equipmentType = "Calistenia"; // bodyweight-friendly fallback
      console.log(`[GENERATE-PLAN] Travel mode active until ${profileForTravel?.travel_mode_until}, equipment: ${profileForTravel?.travel_equipment}`);
    }

    const skillProfile = getSkillProfile(specificGoal);
    if (skillProfile) {
      console.log(`[GENERATE-PLAN] Skill profile detected: "${specificGoal}" → muscles=${skillProfile.priorityMuscles.join(",")}, patterns=${skillProfile.priorityPatterns.join(",")}`);
    }

    const config: UserConfig = {
      userLevel,
      goal,
      exerciseType: equipmentType,
      intensityLevel,
      specificGoal,
      priorityMuscles: parsePriorityMuscles(specificGoal),
      keyLifts: scanProtocol?.keyLifts ?? [],
    };

    const { data: allExercises } = await supabase
      .from("exercises")
      .select("id, name, muscle_group, image_url, video_url, exercise_type, movement_pattern, level, priority, stimulus_type, load_level, fatigue_level, recommended_order, skill_tag, progression_order, is_stable, is_progressable, high_tension")
      .eq("is_stable", true)
      .eq("is_progressable", true)
      .eq("high_tension", true);

    const exerciseLib: Record<string, ExerciseRow[]> = {};
    for (const ex of (allExercises || []) as ExerciseRow[]) {
      const g = ex.muscle_group || "Otro";
      if (!exerciseLib[g]) exerciseLib[g] = [];
      exerciseLib[g].push(ex);
    }

    console.log(`[GENERATE-PLAN] Exercise library: ${Object.entries(exerciseLib).map(([k, v]) => `${k}:${v.length}`).join(", ")}`);

    // ─── Find skill progressions ───
    let skillProgressions: ExerciseRow[] = [];
    if (skillProfile) {
      skillProgressions = ((allExercises || []) as ExerciseRow[])
        .filter(ex => ex.skill_tag === skillProfile.skillTag && ex.progression_order !== null)
        .sort((a, b) => (a.progression_order ?? 0) - (b.progression_order ?? 0));
      
      // Filter by user level: include exercises up to userLevel+1 in progression order
      // This gives the user their current progression step + the next one to work towards
      if (skillProgressions.length > 0) {
        const maxProgression = Math.min(userLevel + 1, skillProgressions.length);
        skillProgressions = skillProgressions.slice(0, maxProgression);
        console.log(`[GENERATE-PLAN] Skill progressions for "${skillProfile.skillTag}": ${skillProgressions.map(e => `${e.name}(#${e.progression_order})`).join(" → ")}`);
      }
    }

    console.log(`[GENERATE-PLAN] User: level=${userLevel}, intensity=${intensityLevel}, goal=${goal}, equipment=${equipmentType}, specificGoal="${specificGoal}"`);

    // ─── LOAD EXISTING PLAN AND USER PREFERENCES TO PRESERVE ADJUSTMENTS ───
    const preferencesResult = await supabase
      .from("exercise_user_preferences")
      .select("original_exercise_name, preferred_exercise_name, preferred_weight")
      .eq("user_id", targetUserId);

    // Pesos de las sesiones anteriores del piloto (las rutinas del usuario no se regeneran).
    const existingWorkouts = autopilotDays(currentPlan.days);
    
    // Build maps of user preferences
    const exerciseSwaps = new Map<string, string>();
    const exerciseWeights = new Map<string, string>();
    
    if (preferencesResult.data) {
      for (const pref of preferencesResult.data) {
        if (pref.preferred_exercise_name) {
          exerciseSwaps.set(pref.original_exercise_name, pref.preferred_exercise_name);
        }
        if (pref.preferred_weight) {
          exerciseWeights.set(pref.original_exercise_name, pref.preferred_weight);
        }
      }
      console.log(`[GENERATE-PLAN] Loaded ${exerciseSwaps.size} exercise swaps and ${exerciseWeights.size} weight preferences`);
    }
    
    // Also check existing plan for exercises (fallback if preferences not yet migrated)
    const existingExerciseMap = new Map<string, { weight: string; series?: number; reps?: string }>();
    for (const day of existingWorkouts) {
      if (day.type === "gimnasio" && day.exercises) {
        for (const ex of day.exercises) {
          const key = `${day.day}:${ex.name}`;
          existingExerciseMap.set(key, {
            weight: ex.weight || "",
            series: ex.series,
            reps: typeof ex.reps === "string" ? ex.reps : undefined,
          });
        }
      }
    }
    
    if (existingExerciseMap.size > 0) {
      console.log(`[GENERATE-PLAN] Found ${existingExerciseMap.size} existing exercises in plan`);
    }

    // Las rutinas del usuario cuentan para sus días de entreno y para el máximo de 7: el piloto solo
    // prepara las sesiones que faltan, en las claves libres (primero los días que eligió).
    const frequency = Number.isFinite(daysAvailable) ? Math.min(daysAvailable, 7) : 4;
    const run = planAutopilotRun(currentPlan.days, { frequency, chosenDays, force });
    console.log(`[GENERATE-PLAN] ${run.kept.length} custom routines kept; autopilot sessions: ${run.slots} on keys ${run.keys.join(",") || "none"}`);
    const gymSplit = getGymSplit(Math.min(Math.max(run.slots, 1), 6), skillProfile);
    const weeklyPlan = run.slots > 0
      ? buildWeeklyPlan(gymSplit, sports, run.slots, config, exerciseLib, rules, skillProfile, run.keys)
      : [];

    // ─── APPLY USER PREFERENCES (SWAPS + WEIGHTS) ───
    // Priority: USER PREFERENCE > SCAN DATA > ONBOARDING
    for (const day of weeklyPlan) {
      if (day.type === "gimnasio" && day.exercises) {
        day.exercises = day.exercises.map((ex) => {
          const key = `${day.day}:${ex.name}`;
          const existing = existingExerciseMap.get(key);
          
          // PRIORITY 1A: User has swapped this exercise for another
          const swappedName = exerciseSwaps.get(ex.name);
          if (swappedName) {
            console.log(`[GENERATE-PLAN] Applying user swap: ${ex.name} → ${swappedName}`);
            // Find the swapped exercise details from the library
            const swappedEx = Object.values(exerciseLib)
              .flat()
              .find((e) => e.name === swappedName);
            
            if (swappedEx) {
              ex = {
                ...ex,
                exercise_id: swappedEx.id,
                name: swappedName,
                image_url: swappedEx.image_url || ex.image_url,
                video_url: swappedEx.video_url || ex.video_url,
                muscle_group: swappedEx.muscle_group,
                exercise_type: swappedEx.exercise_type,
              };
            }
          }
          
          // PRIORITY 1B: User has a preferred weight for this exercise
          const preferredWeight = exerciseWeights.get(ex.name);
          if (preferredWeight && preferredWeight.trim() !== "") {
            console.log(`[GENERATE-PLAN] Applying user preferred weight for ${ex.name}: ${preferredWeight}`);
            return {
              ...ex,
              weight: preferredWeight,
              series: existing?.series ?? ex.series,
              reps: existing?.reps ?? ex.reps,
            };
          }
          
          // PRIORITY 1C: User has manually set this exercise in existing plan
          if (existing && existing.weight && existing.weight.trim() !== "") {
            console.log(`[GENERATE-PLAN] Preserving existing plan weight for ${ex.name}: ${existing.weight}`);
            return {
              ...ex,
              weight: existing.weight,
              series: existing.series ?? ex.series,
              reps: existing.reps ?? ex.reps,
            };
          }
          
          // PRIORITY 2: New exercise or never touched → estimate from scan/onboarding
          return ex;
        });
        
        // Apply estimation only to exercises without user adjustments
        day.exercises = equipmentType === "Calistenia"
          ? day.exercises.map((e: Record<string, unknown>) => ({ ...e, weight: "" }))
          : applyWeightEstimation(day.exercises, scanData, userWeightData);
      }
    }

    // ─── Inject skill progressions into gym days ───
    if (skillProgressions.length > 0 && skillProfile) {
      let progressionExercises = skillProgressions.map(ex => ({
        exercise_id: ex.id,
        name: ex.name,
        series: rules.series_p1_max,
        reps: rules.reps_fuerza,
        weight: "",
        rest: rules.rest_fuerza,
        image_url: ex.image_url || undefined,
        video_url: ex.video_url || undefined,
        muscle_group: ex.muscle_group,
        exercise_type: ex.exercise_type,
        is_progression: true,
      }));

      // Apply weight estimation to skill progressions (SCAN DATA PRIORITIZED)
      if (equipmentType !== "Calistenia") progressionExercises = applyWeightEstimation(progressionExercises, scanData, userWeightData);

      // Distribute progressions across gym days that train relevant muscles
      let progIdx = 0;
      for (const day of weeklyPlan) {
        if (day.type !== "gimnasio" || !day.exercises) continue;
        const muscles = (day.muscle_focus || "").split(" · ");
        const isRelevant = muscles.some((m: string) => skillProfile.priorityMuscles.includes(m));
        if (isRelevant && progIdx < progressionExercises.length) {
          // Insert progression exercises at the beginning of the session
          day.exercises.unshift(progressionExercises[progIdx]);
          progIdx++;
          if (progIdx >= progressionExercises.length) progIdx = 0; // cycle
        }
      }
      console.log(`[GENERATE-PLAN] Injected ${progressionExercises.length} progression exercises across gym days`);
    }

    for (const day of weeklyPlan) {
      if (day.type === "gimnasio") {
        console.log(`[GENERATE-PLAN] ${day.day} (${day.routine_name}): ${(day.exercises || []).length} exercises`);
      }
    }

    const diet = detectDiet(onb.nutrition_preferences, onb.allergies);
    // El protocolo del scan (si viene al aplicar el scan) ajusta la proteína por
    // kilo y las calorías; sin protocolo, el resultado es el de siempre.
    const macros = includeNutrition && weight !== null
      ? calcNutritionMacros(weight, goal, diet, scanProtocol
        ? {
          proteinPerKg: scanProtocol.proteinPerKg,
          calorieAdjustmentKcal: scanProtocol.calorieAdjustmentKcal,
        }
        : null)
      : null;
    let meals = getMeals(goal, diet, onb.allergies);

    // Try AI-personalized meals based on user's actual food preferences.
    // Gated by the same entitlement that grants the nutrition plan itself, so the
    // free campaign gets personalized meals too instead of the generic bank.
    if (macros && weight !== null && includeNutrition) {
      try {
      const aiResp = await fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/ai-generate-meals`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          preferences: onb.nutrition_preferences || "",
          allergies: onb.allergies || "",
          goal,
          macros,
          weight,
        }),
      });
      if (aiResp.ok) {
        const aiData = await aiResp.json();
        if (Array.isArray(aiData.meals) && aiData.meals.length >= 3) {
          meals = aiData.meals;
          console.log(`[GENERATE-PLAN] AI meals OK: ${meals.length}`);
        }
      } else {
        console.log(`[GENERATE-PLAN] AI meals fallback (status ${aiResp.status})`);
      }
      } catch (e) {
        console.log(`[GENERATE-PLAN] AI meals error, using fallback: ${e}`);
      }
    }

    console.log(`[GENERATE-PLAN] Nutrition: diet=${diet}, goal=${goal}, macros=${JSON.stringify(macros)}, meals=${includeNutrition ? meals.length : 0}`);

    // Reject inconsistent generated targets before writing either plan. Never
    // silently replace a generated prescription with capped/invented values.
    // Without a valid body weight there are no macros: keep the existing
    // nutrition plan untouched instead of failing the whole training update.
    const writeNutrition = includeNutrition && macros !== null;
    if (includeNutrition && macros === null) console.log("[GENERATE-PLAN] No valid weight: nutrition plan left unchanged");
    const macroError = writeNutrition ? nutritionMacroError(macros) : null;
    if (macroError) throw new Error(macroError);

    // Se vuelve a leer el plan justo antes de guardar: una rutina que el usuario haya guardado
    // mientras se preparaba el plan también se queda (mergePlan nunca la quita ni la mueve).
    const latestPlan = await readPlan();
    if (!paidCoaching && !adminSelf && latestPlan.exists && hasAutopilotSessions(latestPlan.days)) {
      // Otra petición acaba de preparar la rutina inicial gratis: se conserva esa.
      const { error: readyError } = await supabase.from("profiles").update({ plan_status: "plan_ready" }).eq("user_id", targetUserId);
      if (readyError) throw readyError;
      return existingResponse(latestPlan.days);
    }
    const mergedPlan = mergePlan(latestPlan.days, weeklyPlan as unknown as DayPlan[], frequency);
    const finalRun = planAutopilotRun(latestPlan.days, { frequency });
    const savedAt = new Date().toISOString();
    if (latestPlan.exists) {
      if (JSON.stringify(mergedPlan) !== JSON.stringify(latestPlan.days)) {
        const { error: trainingError } = await supabase.from("training_plan")
          .update({ workouts_json: mergedPlan, updated_at: savedAt }).eq("user_id", targetUserId);
        if (trainingError) throw trainingError;
      }
    } else {
      // Sin fila todavía: se crea. Si otra petición la creó un instante antes, no se pisa.
      const { error: trainingError } = await supabase.from("training_plan").upsert(
        { user_id: targetUserId, workouts_json: mergedPlan, updated_at: savedAt },
        { onConflict: "user_id", ignoreDuplicates: true },
      );
      if (trainingError) throw trainingError;
    }
    const autopilotCount = autopilotDays(mergedPlan).length;
    if (writeNutrition) {
      const { error } = await supabase.from("nutrition_plan").upsert(
        { user_id: targetUserId, macros_json: macros, meals_json: meals, updated_at: new Date().toISOString() },
        { onConflict: "user_id" },
      );
      if (error) throw error;
    }
    const { error: readyError } = await supabase.from("profiles").update({ plan_status: "plan_ready" }).eq("user_id", targetUserId);
    if (readyError) throw readyError;

    console.log(`[GENERATE-PLAN] Plan generated for ${targetUserId}: ${autopilotCount} autopilot sessions + ${finalRun.kept.length} custom routines kept${finalRun.full ? " (custom routines fill the week)" : ""}, skill="${specificGoal}"`);

    // Auto-sync Google Calendar (fire-and-forget) if user has connected
    try {
      const { data: tok } = await supabase
        .from("google_calendar_tokens")
        .select("user_id")
        .eq("user_id", targetUserId)
        .maybeSingle();
      if (tok) {
        const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
        fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/gcal-sync`, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${serviceKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ user_id: targetUserId }),
        }).catch((e) => console.log(`[GENERATE-PLAN] gcal-sync trigger failed: ${e}`));
        console.log(`[GENERATE-PLAN] Triggered gcal-sync for ${targetUserId}`);
      }
    } catch (e) {
      console.log(`[GENERATE-PLAN] gcal-sync skipped: ${e}`);
    }

    return new Response(JSON.stringify({
      success: true, training_days: mergedPlan.length, macros: includeNutrition ? macros : null, meals_count: includeNutrition ? meals.length : 0,
      // Rutinas del usuario respetadas, sesiones del piloto y si sus rutinas ya cubren sus días
      // (entonces el piloto no añade nada). Los clientes dicen «Hemos respetado tus N rutinas».
      kept_custom: finalRun.kept.length, autopilot_days: autopilotCount, custom_full: finalRun.full,
      skill_profile: skillProfile ? { muscles: skillProfile.priorityMuscles, patterns: skillProfile.priorityPatterns } : null,
    }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
  } catch (error) {
    console.error("[GENERATE-PLAN] Error:", errorMessage(error));
    return new Response(JSON.stringify({ error: errorMessage(error) }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" }, status: 500,
    });
  }
});
