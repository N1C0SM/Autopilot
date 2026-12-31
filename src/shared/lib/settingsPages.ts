/**
 * Título (pequeño y centrado en la barra) de cada sección de Ajustes al abrirla: el mismo que `navigationTitle` en la app
 * nativa (AccountView.swift). «Ajustes» queda como el botón de volver, nunca como título repetido.
 */
export const SETTINGS_PAGE_TITLES: Record<string, string> = {
  "ajustes-perfil": "Perfil",
  "ajustes-amigos": "Amigos",
  "ajustes-datos": "Tus datos y objetivo",
  "ajustes-plan": "Suscripción",
  "ajustes-cuentas": "Cuentas en este dispositivo",
  "ajustes-entreno": "Tu forma de entrenar",
  "ajustes-avisos": "Notificaciones",
  "ajustes-apariencia": "Apariencia",
  "ajustes-sugerencias": "Sugerencias",
  "ajustes-contrasena": "Contraseña",
  "ajustes-privacidad": "Privacidad y mis datos",
  "ajustes-legal": "Legal",
  "ajustes-eliminar": "Eliminar cuenta",
};

/** Hueco a la derecha de la barra para la acción de una pantalla abierta (Guardar). */
export const NAV_ACTION_ID = "nav-action";
