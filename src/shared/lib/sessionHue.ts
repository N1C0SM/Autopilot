import { figureSlug } from "@/shared/lib/bundledFigure";

/** El color de cada tipo de sesión, el mismo en portadas, filas y calendario (`SessionHue` en la app): empuje granate, tirón azul cielo, pierna oliva, core crema y descanso rosa. */
export type SessionHue = "push" | "pull" | "legs" | "core" | "rest";

const RULES: [SessionHue, RegExp][] = [
  ["push", /^(press|pec-deck|aperturas|elevacion-lateral|extension-triceps|serratus)/],
  ["pull", /^(jalon|remo|pullover|pajaros|curl-biceps|curl-martillo)/],
  ["legs", /^(abductores|aductores|curl-femoral|extension-cuadriceps|gemelos|hip-thrust|patada|peso-muerto|prensa)/],
  ["rest", /^(paseo|respiracion|movilidad)/],
];

export function sessionHue(exercises: string[]): SessionHue {
  const slug = exercises.map((name) => figureSlug(name)).find(Boolean) ?? "";
  return RULES.find(([, rule]) => rule.test(slug))?.[0] ?? "core";
}

const TONES = { push: "granate", pull: "cielo", legs: "oliva", core: "crema", rest: "rosa" } as const;
/** La clase que pone su color y su tinta. */
export const hueClass = (hue: SessionHue) => `tone tone-${TONES[hue]}`;
export const hueTop = (hue: SessionHue, alpha = 1) => `hsl(var(--tone-${TONES[hue]}-a) / ${alpha})`;
