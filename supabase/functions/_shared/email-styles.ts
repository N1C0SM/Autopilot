/**
 * Estilos compartidos para todos los templates de email de Autopilot.
 * Dark theme coherente con la marca y compatible con clientes de correo comunes.
 *
 * Paleta:
 *   --background: #0B0A0A  (systemBackground dark)
 *   --card:       #151414  (bg-card)
 *   --primary:    #D8B25E  (dorado único de marca)
 *   --foreground: #F7F5F3
 *   --muted-fg:   #B1AEA9  (muted-foreground)
 *   --border:     #282625  (separador)
 */

export const emailColors = {
  background: '#0B0A0A',
  card: '#151414',
  gold: '#D8B25E',
  text: '#F7F5F3',
  muted: '#B1AEA9',
  border: '#282625',
} as const

export const emailFontFamily = '"Inter", Arial, sans-serif'

export const email = {
  main: {
    backgroundColor: emailColors.background,
    padding: '24px 12px',
    fontFamily: emailFontFamily,
    WebkitFontSmoothing: 'antialiased' as const,
  },

  container: {
    maxWidth: '560px',
    margin: '0 auto',
    padding: '0',
    backgroundColor: emailColors.background,
    borderRadius: '28px',
    overflow: 'hidden' as const,
  },

  /** Cabecera sobria con la firma de marca. */
  header: {
    backgroundColor: emailColors.background,
    padding: '36px 32px 0',
    textAlign: 'center' as const,
  },

  logo: {
    fontFamily: emailFontFamily,
    fontSize: '26px',
    fontWeight: 700 as const,
    color: emailColors.gold,
    letterSpacing: '-0.05em',
    lineHeight: '1',
    margin: '0 0 24px',
    display: 'block' as const,
  },

  /** Cuerpo principal */
  body: {
    backgroundColor: emailColors.background,
    padding: '32px 32px 0',
  },

  h1: {
    fontFamily: emailFontFamily,
    fontSize: '28px',
    fontWeight: 700 as const,
    color: emailColors.text,
    letterSpacing: '0',
    lineHeight: '1.25',
    margin: '0 0 16px',
  },

  h2: {
    fontFamily: emailFontFamily,
    fontSize: '17px',
    fontWeight: 600 as const,
    color: emailColors.text,
    letterSpacing: '0',
    lineHeight: '1.4',
    margin: '0 0 12px',
  },

  text: {
    fontFamily: emailFontFamily,
    fontSize: '15px',
    color: emailColors.text,
    lineHeight: '1.6',
    margin: '0 0 20px',
  },

  textMuted: {
    fontFamily: emailFontFamily,
    fontSize: '15px',
    color: emailColors.muted,
    lineHeight: '1.6',
    margin: '0 0 20px',
  },

  small: {
    fontFamily: emailFontFamily,
    fontSize: '13px',
    color: emailColors.muted,
    lineHeight: '1.6',
    margin: '0 0 16px',
  },

  /** CTA dorado en píldora, con texto oscuro de alto contraste. */
  button: {
    backgroundColor: emailColors.gold,
    color: emailColors.background,
    fontFamily: emailFontFamily,
    fontSize: '15px',
    fontWeight: 700 as const,
    borderRadius: '999px',
    padding: '14px 28px',
    textDecoration: 'none',
    display: 'inline-block' as const,
    letterSpacing: '0',
  },

  buttonContainer: {
    margin: '28px 0',
    textAlign: 'left' as const,
  },

  /** Card oscura para destacar info (código OTP, stats, etc.) */
  card: {
    backgroundColor: emailColors.card,
    borderRadius: '22px',
    padding: '20px 24px',
    margin: '0 0 24px',
  },

  /** Separador sutil */
  hr: {
    borderColor: emailColors.border,
    borderTopWidth: '1px',
    borderStyle: 'solid' as const,
    borderBottomWidth: 0,
    borderLeftWidth: 0,
    borderRightWidth: 0,
    margin: '28px 0',
  },

  /** Código OTP / token */
  code: {
    fontFamily: emailFontFamily,
    fontSize: '32px',
    fontWeight: 800 as const,
    color: emailColors.gold,
    letterSpacing: '0',
    backgroundColor: emailColors.card,
    padding: '16px 12px',
    borderRadius: '999px',
    display: 'inline-block' as const,
    border: 'none',
    margin: '0 0 24px',
  },

  link: {
    fontFamily: emailFontFamily,
    color: emailColors.gold,
    textDecoration: 'underline' as const,
    wordBreak: 'break-all' as const,
  },

  linkMuted: {
    fontFamily: emailFontFamily,
    color: emailColors.muted,
    textDecoration: 'underline' as const,
  },

  /** Footer de cierre */
  footer: {
    backgroundColor: emailColors.background,
    padding: '24px 32px 40px',
  },

  footerText: {
    fontFamily: emailFontFamily,
    fontSize: '13px',
    color: emailColors.muted,
    lineHeight: '1.6',
    margin: '0',
  },
}
