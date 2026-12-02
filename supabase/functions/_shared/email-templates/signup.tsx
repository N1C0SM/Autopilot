/// <reference types="npm:@types/react@18.3.1" />

import * as React from 'npm:react@18.3.1'
import { Body, Button, Container, Head, Heading, Html, Link, Preview, Section, Text } from 'npm:@react-email/components@0.0.22'
import { email as s, emailColors, emailFontFamily } from '../email-styles.ts'
import { EmailBrandMark } from '../email-brand-mark.tsx'

interface SignupEmailProps {
  siteName: string
  siteUrl: string
  recipient: string
  confirmationUrl: string
  token?: string
}

const codeBox = {
  ...s.card,
  textAlign: 'center' as const,
  margin: '4px 0 28px',
}

const codeLabel = {
  fontFamily: emailFontFamily,
  fontSize: '11px',
  fontWeight: 600 as const,
  letterSpacing: '0.18em',
  textTransform: 'uppercase' as const,
  color: emailColors.muted,
  margin: '0 0 10px',
}

const codeDigits = {
  fontFamily: emailFontFamily,
  fontSize: '28px',
  lineHeight: '1.1',
  fontWeight: 700 as const,
  letterSpacing: '2px',
  userSelect: 'all' as const,
  WebkitUserSelect: 'all' as const,
  color: s.code.color,
  whiteSpace: 'nowrap' as const,
  margin: '0',
  display: 'block' as const,
}

const codeMeta = {
  fontFamily: emailFontFamily,
  fontSize: '13px',
  lineHeight: '1.5',
  color: emailColors.muted,
  margin: '12px 0 0',
}

const divider = {
  borderTop: `1px solid ${emailColors.border}`,
  margin: '4px 0 24px',
}

const noticeBox = {
  ...s.card,
  padding: '16px 18px',
  margin: '28px 0 0',
}

const noticeText = {
  fontFamily: emailFontFamily,
  fontSize: '13px',
  lineHeight: '1.6',
  color: emailColors.muted,
  margin: '0',
}

const headerTagline = {
  fontFamily: emailFontFamily,
  fontSize: '13px',
  lineHeight: '1.5',
  color: emailColors.muted,
  margin: '0 0 24px',
  letterSpacing: '0.01em',
}

const fallbackUrl = {
  fontFamily: emailFontFamily,
  fontSize: '12px',
  lineHeight: '1.6',
  color: emailColors.muted,
  margin: '0 0 20px',
  wordBreak: 'break-all' as const,
}

export const SignupEmail = ({ confirmationUrl, token }: SignupEmailProps) => {
  // El servicio entrega el OTP completo en `token`; si algún día llegara un
  // hash largo, no lo pintamos como si fuera un código.
  const otp = typeof token === 'string' && /^\d{4,10}$/.test(token.trim()) ? token.trim() : ''
  return (
    <Html lang="es" dir="ltr">
      <Head />
      <Preview>
        {otp ? `${otp} es tu código de verificación de Autopilot` : 'Confirma tu cuenta de Autopilot'}
      </Preview>
      <Body style={s.main}>
        <Container style={s.container}>
          <EmailBrandMark />
          <Section style={{ ...s.header, padding: '0 32px' }}>
            <Text style={headerTagline}>Entrenamiento y nutrición personalizados</Text>
          </Section>

          <Section style={s.body}>
            <Heading style={s.h1}>Confirma tu cuenta</Heading>
            <Text style={s.text}>
              Ya casi está. {otp ? 'Introduce este código en la app para activar' : 'Pulsa el botón para activar'} tu
              cuenta de Autopilot y empezar con tu plan.
            </Text>

            {otp ? (
              <Section style={codeBox}>
                <Text style={codeLabel}>Código de verificación</Text>
                <Text style={codeDigits}>{otp}</Text>
                <Text style={codeMeta}>Mantén pulsado para copiar · Caduca a los pocos minutos</Text>
              </Section>
            ) : null}

            <Section style={divider} />
            <Text style={s.textMuted}>
              {otp ? 'También puedes confirmar tu cuenta desde el navegador:' : 'Confirma tu cuenta desde el navegador:'}
            </Text>
            <Section style={s.buttonContainer}>
              <Button style={s.button} href={confirmationUrl}>
                Confirmar cuenta
              </Button>
            </Section>

            <Text style={s.small}>Si el botón no funciona, copia y pega este enlace en tu navegador:</Text>
            <Text style={fallbackUrl}>
              <Link href={confirmationUrl} style={s.link}>{confirmationUrl}</Link>
            </Text>

            <Section style={noticeBox}>
              <Text style={noticeText}>
                Por seguridad, no compartas este código con nadie. Si no has creado una cuenta en Autopilot,
                puedes ignorar este correo y no se activará nada.
              </Text>
            </Section>
          </Section>

          <Section style={s.footer}>
            <Text style={s.footerText}>
              Autopilot · Entrenamiento y nutrición personalizados
            </Text>
            <Text style={s.footerText}>
              <Link href="https://autopilotplan.com" style={s.link}>autopilotplan.com</Link>
              {' · '}
              <Link href="https://autopilotplan.com/legal/privacidad" style={s.link}>Privacidad</Link>
              {' · '}
              <Link href="https://autopilotplan.com/legal/terminos" style={s.link}>Términos</Link>
            </Text>
            <Text style={s.footerText}>
              Has recibido este correo porque se usó esta dirección para crear una cuenta en Autopilot.
            </Text>
          </Section>
        </Container>
      </Body>
    </Html>
  )
}

export default SignupEmail
