/**
 * Estilos compartidos para todos los templates de email de Autopilot.
 * Identidad 12-2026, la de la app y el icono: negro, el dorado del logo (#D6B45B), titulares en la
 * letra del sistema en negrita y en minúsculas normales, títulos de sección claros y tarjetas.
 *
 * Paleta:
 *   --background: #0B0A0A  (systemBackground dark)
 *   --card:       #151414  (bg-card)
 *   --primary:    #D6B45B  (dorado de la app, hsl(41 61% 61%))
 *   --foreground: #F7F5F3
 *   --muted-fg:   #B1AEA9  (muted-foreground)
 *   --border:     #282625  (separador)
 */

export const email = {
  main: {
    backgroundColor: '#0B0A0A',
    padding: '24px 12px',
    fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", Arial, sans-serif',
    WebkitFontSmoothing: 'antialiased' as const,
  },

  container: {
    maxWidth: '560px',
    margin: '0 auto',
    padding: '0',
    backgroundColor: '#0B0A0A',
    borderRadius: '0',
    overflow: 'hidden' as const,
  },

  /** Cabecera sobria con la firma de marca. */
  header: {
    backgroundColor: '#0B0A0A',
    padding: '36px 32px 0',
  },

  /** El icono de la app (dorado con el AP negro, `public/email/ap-icon.png`), como en el iPhone. */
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
    fontSize: '11px',
    fontWeight: 700 as const,
    color: '#8A8A8E',
    letterSpacing: '0.2em',
    textTransform: 'uppercase' as const,
    margin: '0 0 20px',
    display: 'block' as const,
  },

  /** Cuerpo principal */
  body: {
    backgroundColor: '#0B0A0A',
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
    color: '#E3E1DD',
    lineHeight: '1.6',
    margin: '0 0 20px',
  },

  textMuted: {
    fontSize: '15px',
    color: '#B1AEA9',
    lineHeight: '1.6',
    margin: '0 0 20px',
  },

  small: {
    fontSize: '13px',
    color: '#B1AEA9',
    lineHeight: '1.6',
    margin: '0 0 16px',
  },

  /** Botón CTA principal — amarillo de marca */
  button: {
    backgroundColor: '#D6B45B',
    backgroundImage: 'linear-gradient(180deg, #E1C47E 0%, #C6A15B 55%, #A8874A 100%)',
    color: '#120F0A',
    fontSize: '15px',
    fontWeight: 700 as const,
    borderRadius: '10px',
    padding: '15px 28px',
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
    backgroundColor: '#151414',
    border: '1px solid #232120',
    borderRadius: '12px',
    padding: '20px 24px',
    margin: '0 0 24px',
  },

  /** Separador sutil */
  hr: {
    borderColor: '#282625',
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
    color: '#D6B45B',
    letterSpacing: '0.18em',
    backgroundColor: '#151414',
    padding: '16px 18px',
    borderRadius: '10px',
    display: 'inline-block' as const,
    border: 'none',
    margin: '0 0 24px',
  },

  link: {
    color: '#D6B45B',
    textDecoration: 'underline' as const,
    wordBreak: 'break-all' as const,
  },

  linkMuted: {
    color: '#B1AEA9',
    textDecoration: 'underline' as const,
  },

  /** Footer de cierre */
  footer: {
    backgroundColor: '#0B0A0A',
    padding: '24px 32px 40px',
  },

  footerText: {
    fontSize: '13px',
    color: '#B1AEA9',
    lineHeight: '1.6',
    margin: '0',
  },
}
