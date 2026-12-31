import autopilot from "@/shared/assets/avatares/autopilot.jpg";
import pantera from "@/shared/assets/avatares/pantera.jpg";
import tortuga from "@/shared/assets/avatares/tortuga.jpg";
import duo from "@/shared/assets/avatares/duo.jpg";
import rugido from "@/shared/assets/avatares/rugido.jpg";
import salto from "@/shared/assets/avatares/salto.jpg";
import press from "@/shared/assets/avatares/press.jpg";
import selfie from "@/shared/assets/avatares/selfie.jpg";

/** Imágenes de Autopilot para la foto de perfil (`AvatarChoice` en la app). `m=` en la URL recuerda cuál es.
 *  Las que se ganan con un logro llevan además `d=`, y en `m=` la mascota de la que salen: así las reconoce lo que solo sabe de las cuatro primeras. */
export const AVATARS = [
  { id: "autopilot", title: "Autopilot", src: autopilot },
  { id: "pantera", title: "Pantera", src: pantera },
  { id: "tortuga", title: "Tortuga", src: tortuga },
  { id: "duo", title: "Las dos", src: duo },
  { id: "rugido", title: "Rugido", src: rugido, of: "pantera" },
  { id: "salto", title: "Salto", src: salto, of: "tortuga" },
  { id: "press", title: "Press", src: press, of: "tortuga" },
  { id: "selfie", title: "Selfi", src: selfie, of: "tortuga" },
] as const;
export type AvatarId = (typeof AVATARS)[number]["id"];

/** Una foto de Autopilot se pinta con el dibujo de hoy, no con la copia que se subió al elegirla (`AvatarView` en la app). */
export const avatarSrc = (url: string) => AVATARS.find((item) => item.id === avatarId(url))?.src ?? url;
export const avatarId = (url: string) => (url.match(/[?&]d=(\w+)/) ?? url.match(/[?&]m=(\w+)/))?.[1];
export const avatarMark = (id: AvatarId) => { const item = AVATARS.find((a) => a.id === id); return item && "of" in item ? `&d=${id}&m=${item.of}` : `&m=${id}`; };
