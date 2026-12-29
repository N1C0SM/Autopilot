/**
 * Estilos compartidos para todos los templates de email de Autopilot.
 * Identidad 12-2026, la de la app y el icono: negro, el amarillo del logo (#FFC91F), titulares en la
 * letra del sistema en negrita y en minúsculas normales, títulos de sección claros y tarjetas.
 *
 * Paleta:
 *   --background: #000000  (systemBackground dark, negro puro como la app)
 *   --card:       #1C1C1E  (bg-card)
 *   --primary:    #FFC91F  (amarillo de la app, hsl(45.5 100% 56%))
 *   --foreground: #F7F5F3
 *   --muted-fg:   #8E8E93  (muted-foreground)
 *   --border:     #38383A  (separador)
 */

export const email = {
  main: {
    backgroundColor: '#000000',
    padding: '24px 12px',
    fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", Arial, sans-serif',
    WebkitFontSmoothing: 'antialiased' as const,
  },

  container: {
    maxWidth: '560px',
    margin: '0 auto',
    padding: '0',
    backgroundColor: '#000000',
    borderRadius: '0',
    overflow: 'hidden' as const,
  },

  /** Cabecera sobria con la firma de marca. */
  header: {
    backgroundColor: '#000000',
    padding: '36px 32px 0',
  },

  /** El icono de la app (amarillo con el AP negro, `public/email/ap-icon.png`), como en el iPhone. */
  logoImg: {
    display: 'block' as const,
    margin: '0 0 20px',
    width: '48px',
    height: '48px',
    borderRadius: '11px',
  },

  /** «AUTOPILOT» como antetítulo pequeño y espaciado, como en la app. */
  logo: {
    fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", Arial, sans-serif',
    fontSize: '13px',
    fontWeight: 600 as const,
    color: '#8E8E93',
    margin: '0 0 20px',
    display: 'block' as const,
  },

  /** Cuerpo principal */
  body: {
    backgroundColor: '#000000',
    padding: '32px 32px 0',
  },

  /** Titular en la letra del sistema, en negrita y en minúsculas normales (como los títulos de la app). */
  h1: {
    fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Display", "Inter", Arial, sans-serif',
    fontSize: '30px',
    fontWeight: 700 as const,
    color: '#F2F2F2',
    letterSpacing: '-0.02em',
    lineHeight: '1.15',
    margin: '0 0 14px',
  },

  /** Título de sección claro («Qué pasa ahora»), como en la app: 18 px en negrita. */
  h2: {
    fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Display", "Inter", Arial, sans-serif',
    fontSize: '18px',
    fontWeight: 700 as const,
    color: '#F2F2F2',
    letterSpacing: '-0.01em',
    lineHeight: '1.3',
    margin: '0 0 12px',
  },

  text: {
    fontSize: '15px',
    color: '#E5E5EA',
    lineHeight: '1.6',
    margin: '0 0 20px',
  },

  textMuted: {
    fontSize: '15px',
    color: '#8E8E93',
    lineHeight: '1.6',
    margin: '0 0 20px',
  },

  small: {
    fontSize: '13px',
    color: '#8E8E93',
    lineHeight: '1.6',
    margin: '0 0 16px',
  },

  /** Botón CTA principal: la píldora dorada de la app (una sola por correo). */
  button: {
    backgroundColor: '#FFC91F',
    color: '#120F0A',
    fontSize: '15px',
    fontWeight: 700 as const,
    borderRadius: '999px',
    padding: '15px 30px',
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
    backgroundColor: '#1C1C1E',
    border: 'none',
    borderRadius: '22px',
    padding: '20px 24px',
    margin: '0 0 24px',
  },

  /** Separador sutil */
  hr: {
    borderColor: '#38383A',
    borderTopWidth: '1px',
    borderStyle: 'solid' as const,
    borderBottomWidth: 0,
    borderLeftWidth: 0,
    borderRightWidth: 0,
    margin: '28px 0',
  },

  /** Código OTP / token */
  code: {
    fontFamily: '"SF Mono", "Fira Code", "Courier New", Courier, monospace',
    fontSize: '32px',
    fontWeight: 700 as const,
    color: '#FFC91F',
    letterSpacing: '0.18em',
    backgroundColor: '#1C1C1E',
    padding: '16px 22px',
    borderRadius: '18px',
    display: 'inline-block' as const,
    border: 'none',
    margin: '0 0 24px',
  },

  link: {
    color: '#FFC91F',
    textDecoration: 'underline' as const,
    wordBreak: 'break-all' as const,
  },

  linkMuted: {
    color: '#8E8E93',
    textDecoration: 'underline' as const,
  },

  /** Footer de cierre */
  footer: {
    backgroundColor: '#000000',
    padding: '24px 32px 40px',
  },

  footerText: {
    fontSize: '13px',
    color: '#8E8E93',
    lineHeight: '1.6',
    margin: '0',
  },
}
