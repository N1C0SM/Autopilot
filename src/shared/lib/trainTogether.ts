/** La invitación tras el primer entreno: mismos textos que `TrainTogether` en la app. */
export const TOGETHER_COPY = { title: "No entrenes solo", send: "Mandar mi rutina", known: "¿Ya usa Autopilot?", later: "Ahora no", done: "Listo" } as const;
export const togetherLine = (name: string) => `Mándale «${name}» a quien entrena contigo. La abre con un enlace y la guarda de un toque, sin tus kilos.`;
/** El enlace y, detrás, cómo encontrarte. */
export const inviteText = (link: string, username: string) => `${link} Añádeme en Amigos: soy @${username}.`;
