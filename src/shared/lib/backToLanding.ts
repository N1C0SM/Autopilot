import { isNativeApp } from "@/shared/lib/platform";

export const LANDING_URL = "https://autopilotplan.com";

/** Flecha atrás de login/registro: en la web vuelve siempre a la landing (autopilotplan.com); en la app nativa, a la bienvenida. */
export const backToLanding = (navigate: (to: string) => void) => {
  if (!isNativeApp() && typeof window !== "undefined" && window.location.hostname.startsWith("app.")) {
    window.location.assign(LANDING_URL);
    return;
  }
  navigate("/");
};
