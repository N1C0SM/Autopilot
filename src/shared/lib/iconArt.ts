import noche from "@/shared/assets/iconos/noche.webp";
import sol from "@/shared/assets/iconos/sol.webp";
import amarillo from "@/shared/assets/iconos/amarillo.webp";
import blanco from "@/shared/assets/iconos/blanco.webp";
import sigilo from "@/shared/assets/iconos/sigilo.webp";
import fuego from "@/shared/assets/iconos/fuego.webp";
import anual from "@/shared/assets/iconos/anual.webp";
import espacio from "@/shared/assets/iconos/espacio.webp";
import diamante from "@/shared/assets/iconos/diamante.webp";
import { AVATARS } from "@/shared/lib/avatarChoices";
import type { Reward } from "@/shared/lib/rewards";

/** Los iconos de la app, dibujados por `scripts/gen-icon.mjs` (`icono-*` en la app). */
export const ICON_ART: Record<string, string> = { noche, sol, amarillo, blanco, sigilo, fuego, anual, espacio, diamante };
/** La miniatura de un premio, si es algo que se ve. */
export const rewardImage = ({ kind, id }: Reward) => (kind === "face" || kind === "icon" ? ICON_ART[id] ?? AVATARS.find((item) => item.id === id)?.src : undefined);
