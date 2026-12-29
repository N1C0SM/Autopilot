/**
 * La pantera viva: el mismo dibujo, deformado por zonas en directo. Habla (abre y cierra la boca), parpadea y mueve
 * cabeza, mano y cola. `RIG` marca dónde está cada cosa en el dibujo (píxeles) y `PANTHER_GLSL` es el mismo sombreado
 * que usa la app (`PantherRig` en OtherViews.swift): si cambias uno, cambia el otro (lo vigila la prueba).
 */
export interface Rig { size: number[]; eyes: number[]; mouth: number[]; neck: number[]; head: number[]; hand: number[]; tail: number[]; pivots: number[]; wave: number }
export const RIG: Record<string, Rig> = {
  alto: { size: [501, 658], eyes: [327, 95, 388, 118], mouth: [340, 153, 329, 198], neck: [322, 235, 34], head: [348, 95, 150, 160], hand: [125, 215, 215, 190], tail: [54, 560, 85, 110], pivots: [150, 365, 112, 648], wave: 1.5 },
  explica: { size: [483, 657], eyes: [255, 88, 310, 113], mouth: [267, 140, 262, 167], neck: [250, 215, 32], head: [272, 88, 150, 150], hand: [70, 200, 95, 170], tail: [54, 560, 85, 110], pivots: [50, 350, 118, 648], wave: 1 },
  anima: { size: [617, 613], eyes: [380, 90, 445, 111], mouth: [395, 147, 385, 200], neck: [375, 240, 38], head: [395, 95, 150, 165], hand: [130, 255, 130, 150], tail: [70, 475, 95, 110], pivots: [190, 330, 125, 560], wave: 0.9 },
  movil: { size: [510, 660], eyes: [265, 71, 320, 88], mouth: [0, 0, 0, 1], neck: [262, 205, 0], head: [270, 85, 130, 150], hand: [95, 215, 130, 175], tail: [45, 610, 75, 75], pivots: [150, 330, 95, 660], wave: 0.4 },
  senala: { size: [463, 658], eyes: [320, 100, 374, 130], mouth: [0, 0, 0, 1], neck: [310, 240, 0], head: [335, 105, 140, 160], hand: [190, 265, 130, 130], tail: [54, 560, 85, 110], pivots: [150, 200, 118, 648], wave: 0.4 },
};

/** Boca cerrada (0-1), cabeza, mano y cola (radianes) y parpadeo (0-1) en el segundo `t`. */
export const pantherMove = (rig: Rig, t: number, talk: number) => {
  const syllable = Math.abs(Math.sin(t * 9.5)) * (0.62 + 0.38 * Math.sin(t * 3.1 + 1));
  const blink = (t + 1.2) % 3.3;
  return {
    shut: 0.82 - talk * syllable * 0.82,
    head: 0.028 * Math.sin(t * 1.3) + talk * 0.05 * Math.sin(t * 4.2),
    hand: rig.wave * (0.03 * Math.sin(t * 1.1) + talk * 0.085 * Math.sin(t * 5.3)),
    tail: 0.13 * Math.sin(t * 1.7) + 0.05 * Math.sin(t * 2.9),
    blink: blink < 0.18 ? Math.sin((blink / 0.18) * Math.PI) : 0,
  };
};

export const PANTHER_GLSL = `float blob(vec2 p, vec4 c) { return 1.0 - smoothstep(0.62, 1.0, length((p - c.xy) / c.zw)); }
vec2 spin(vec2 p, vec2 c, float a) { vec2 d = p - c; float s = sin(a); float k = cos(a); return c + vec2(k * d.x + s * d.y, k * d.y - s * d.x); }
vec2 rig(vec2 p) {
  p = spin(p, u_pivots.zw, u_move.w * blob(p, u_tail));
  p = spin(p, u_pivots.xy, u_move.z * blob(p, u_hand));
  p = spin(p, u_neck.xy, u_move.y * blob(p, u_head));
  if (u_neck.z > 0.0) {
    vec2 axis = u_mouth.zw - u_mouth.xy;
    float len = length(axis);
    axis /= len;
    vec2 d = p - u_mouth.xy;
    float t = dot(d, axis) / len;
    float c = u_move.x * (1.0 - smoothstep(0.9, 1.9, abs(d.y * axis.x - d.x * axis.y) / u_neck.z));
    float from = t < 0.0 ? t : (t < 1.0 - c ? t / (1.0 - c) : t + c * (1.0 - min((t - 1.0 + c) / 1.5, 1.0)));
    p += axis * (from - t) * len;
  }
  return p;
}
float lid(vec2 p, vec2 eye) {
  vec2 d = p - eye;
  return (1.0 - smoothstep(0.8, 1.05, length(d / vec2(20.0, 15.0)))) * (1.0 - smoothstep(-1.5, 1.5, d.y - (32.0 * u_neck.w - 16.0)));
}
vec4 panther(vec2 at) {
  vec2 p = rig(vec2(at.x, 1.0 - at.y) * vec2(u_size.x + 80.0, u_size.y + 40.0) - 40.0);
  vec2 uv = (p + 40.0) / vec2(u_size.x + 80.0, u_size.y + 40.0);
  vec4 color = PIXEL(vec2(uv.x, 1.0 - uv.y));
  float shut = max(lid(p, u_eyes.xy), lid(p, u_eyes.zw)) * color.a;
  return vec4(mix(color.rgb, vec3(0.125, 0.11, 0.105), shut), color.a);
}`;
