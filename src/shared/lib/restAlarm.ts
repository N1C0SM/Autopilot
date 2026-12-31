import campana from "@/shared/assets/sonidos/campana.wav";
import gong from "@/shared/assets/sonidos/gong.wav";
import pitido from "@/shared/assets/sonidos/pitido.wav";
import silbato from "@/shared/assets/sonidos/silbato.wav";
import subida from "@/shared/assets/sonidos/subida.wav";
import boxeo from "@/shared/assets/sonidos/boxeo.wav";
import ballena from "@/shared/assets/sonidos/ballena.wav";
import despertador from "@/shared/assets/sonidos/despertador.wav";
import campanadas from "@/shared/assets/sonidos/campanadas.wav";
import { hapticNotify } from "@/shared/lib/native";

/** Lo que suena y vibra al acabar el descanso (`RestAlarm` en la app): se elige en Ajustes → Tu forma de entrenar. */
export const REST_SOUNDS = [
  { id: "campana", title: "Campana", url: campana },
  { id: "pitido", title: "Pitido", url: pitido },
  { id: "silbato", title: "Silbato", url: silbato },
  { id: "gong", title: "Gong", url: gong },
  { id: "subida", title: "Subida", url: subida },
  // Los que se ganan con un logro (`ACHIEVEMENT_REWARDS`): se pueden oír, no elegir.
  { id: "boxeo", title: "Campana de boxeo", url: boxeo },
  { id: "ballena", title: "Ballena", url: ballena },
  { id: "despertador", title: "Despertador", url: despertador },
  { id: "campanadas", title: "Campanadas", url: campanadas },
] as const;
export const REST_COPY = {
  header: "Al acabar el descanso",
  footer: "Toca un sonido para oírlo. El tuyo puede ser cualquier canción que tengas como archivo: suenan los primeros 15 segundos.",
  none: "Sin sonido", own: "Tu sonido", choose: "Elegir archivo", vibrate: "Vibrar", failed: "No se pudo usar ese archivo. Prueba con otro, en MP3 o M4A.",
};
/** «ninguno», «propio» o uno de `REST_SOUNDS`. */
export type RestSound = "ninguno" | "propio" | (typeof REST_SOUNDS)[number]["id"];

const KEY = "autopilot:rest-sound", VIBRATE = "autopilot:rest-vibrate", OWN = "autopilot:rest-own", OWN_NAME = "autopilot:rest-own-name";
const read = (key: string) => { try { return localStorage.getItem(key); } catch { return null; } };
const write = (key: string, value: string) => { try { localStorage.setItem(key, value); return true; } catch { return false; } };

export const ownRestSound = () => (read(OWN) ? read(OWN_NAME) || "Tu sonido" : null);
export function getRestSound(): RestSound {
  const value = read(KEY);
  if (value === "ninguno" || REST_SOUNDS.some((sound) => sound.id === value)) return value as RestSound;
  return value === "propio" && read(OWN) ? "propio" : "campana";
}
export const setRestSound = (sound: RestSound) => { write(KEY, sound); return sound; };
export const getRestVibrate = () => read(VIBRATE) !== "0";
export const setRestVibrate = (on: boolean) => { write(VIBRATE, on ? "1" : "0"); return on; };

type AudioWindow = Window & { webkitAudioContext?: typeof AudioContext };
let shared: AudioContext | null = null;
const context = () => {
  const Ctx = window.AudioContext || (window as AudioWindow).webkitAudioContext;
  if (!shared && Ctx) shared = new Ctx();
  return shared;
};
/** El navegador solo deja sonar tras un toque: con el primero del entreno queda listo para cuando acabe el descanso. */
export function unlockRestSound() { try { void context()?.resume(); } catch { /* sin audio */ } }

let playing: AudioBufferSourceNode | null = null;
export function stopRestSound() { try { playing?.stop(); } catch { /* ya parado */ } playing = null; }
export async function playRestSound(sound: RestSound = getRestSound()) {
  stopRestSound();
  const url = sound === "propio" ? read(OWN) : REST_SOUNDS.find((item) => item.id === sound)?.url;
  const ctx = url ? context() : null;
  if (!url || !ctx) return;
  try {
    await ctx.resume();
    const buffer = await ctx.decodeAudioData(await (await fetch(url)).arrayBuffer());
    playing = ctx.createBufferSource();
    playing.buffer = buffer;
    playing.connect(ctx.destination);
    playing.start();
  } catch { /* audio bloqueado */ }
}

/** Se acabó el descanso. */
export function ringRest() {
  void playRestSound();
  if (!getRestVibrate()) return;
  try { navigator.vibrate?.([300, 120, 300, 120, 500]); } catch { /* sin vibración */ }
  void hapticNotify("success");
}

const RATE = 22_050, SECONDS = 15;
/** Un WAV mono de 16 bits, para que quepa en el dispositivo. */
export function encodeWav(samples: Float32Array, rate: number): Uint8Array {
  const view = new DataView(new ArrayBuffer(44 + samples.length * 2));
  const text = (at: number, value: string) => [...value].forEach((char, i) => view.setUint8(at + i, char.charCodeAt(0)));
  text(0, "RIFF"); view.setUint32(4, 36 + samples.length * 2, true); text(8, "WAVEfmt "); view.setUint32(16, 16, true);
  view.setUint16(20, 1, true); view.setUint16(22, 1, true); view.setUint32(24, rate, true); view.setUint32(28, rate * 2, true);
  view.setUint16(32, 2, true); view.setUint16(34, 16, true); text(36, "data"); view.setUint32(40, samples.length * 2, true);
  samples.forEach((value, i) => view.setInt16(44 + i * 2, Math.max(-1, Math.min(1, value)) * 32767, true));
  return new Uint8Array(view.buffer);
}
/** Tu canción: los primeros 15 segundos, guardados solo en este dispositivo. */
export async function importRestSound(file: File): Promise<boolean> {
  try {
    const decoded = await context()!.decodeAudioData(await file.arrayBuffer());
    const length = Math.ceil(Math.min(decoded.duration, SECONDS) * RATE);
    const offline = new OfflineAudioContext(1, length, RATE);
    const source = offline.createBufferSource(), gain = offline.createGain();
    source.buffer = decoded;
    gain.gain.setValueAtTime(1, Math.max(0, length / RATE - 0.8));
    gain.gain.linearRampToValueAtTime(0, length / RATE);
    source.connect(gain).connect(offline.destination);
    source.start();
    const bytes = encodeWav((await offline.startRendering()).getChannelData(0), RATE);
    let binary = "";
    for (let i = 0; i < bytes.length; i += 8192) binary += String.fromCharCode(...bytes.subarray(i, i + 8192));
    if (!write(OWN, `data:audio/wav;base64,${btoa(binary)}`)) return false;
    write(OWN_NAME, file.name.replace(/\.[^.]+$/, "").slice(0, 60));
    setRestSound("propio");
    return true;
  } catch { return false; }
}
