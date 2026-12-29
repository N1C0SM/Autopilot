import autopilot from "@/shared/assets/avatares/autopilot.jpg";
import pantera from "@/shared/assets/avatares/pantera.jpg";
import tortuga from "@/shared/assets/avatares/tortuga.jpg";
import duo from "@/shared/assets/avatares/duo.jpg";

/** Imágenes de Autopilot para la foto de perfil (`AvatarChoice` en la app). `m=` en la URL recuerda cuál es. */
export const AVATARS = [
  { id: "autopilot", title: "Autopilot", src: autopilot },
  { id: "pantera", title: "Pantera", src: pantera },
  { id: "tortuga", title: "Tortuga", src: tortuga },
  { id: "duo", title: "Las dos", src: duo },
] as const;
export type AvatarId = (typeof AVATARS)[number]["id"];

/** Una foto de Autopilot se pinta con el dibujo de hoy, no con la copia que se subió al elegirla (`AvatarView` en la app). */
export const avatarSrc = (url: string) => AVATARS.find((item) => item.id === url.match(/[?&]m=(\w+)/)?.[1])?.src ?? url;
