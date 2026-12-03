/// <reference types="npm:@types/react@18.3.1" />
import * as React from 'npm:react@18.3.1'
import { Body, Button, Container, Head, Heading, Hr, Html, Preview, Section, Text, Img } from 'npm:@react-email/components@0.0.22'
import { email as s } from '../email-styles.ts'
import type { TemplateEntry } from './registry.ts'

interface TrialEndingProps {
  name?: string
  daysLeft?: number
  manageUrl?: string
}

const TrialEndingEmail = ({
  name,
  daysLeft = 2,
  manageUrl = 'https://autopilotplan.com/dashboard?section=settings',
}: TrialEndingProps) => {
  const isLastDay = daysLeft <= 1
  const headline = isLastDay
    ? 'Tu prueba gratuita termina mañana'
    : `Tu prueba gratuita termina en ${daysLeft} días`

  return (
    <Html lang="es" dir="ltr">
      <Head>
        <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Big+Shoulders+Display:wght@800&display=swap" />
      </Head>
      <Preview>{headline} · Si quieres seguir, no tienes que hacer nada</Preview>
      <Body style={s.main}>
        <Container style={s.container}>
          <Section style={s.header}>
            <Img src="https://autopilotplan.com/email/ap-icon.png" width="48" height="48" alt="Autopilot" style={s.logoImg} />
          <Text style={s.logo}>Autopilot</Text>
          </Section>
          <Section style={s.body}>
            <Heading style={s.h1}>
              {name ? `${name}, ${headline.charAt(0).toLowerCase()}${headline.slice(1)}` : headline}.
            </Heading>
            <Text style={s.text}>
              Ese día empieza tu suscripción, al precio que viste al activar la prueba,
              y tu plan sigue adaptándose a cada entreno.
              Si quieres seguir, no tienes que hacer nada.
            </Text>
            <Hr style={s.hr} />
            <Heading as="h2" style={s.h2}>¿Necesitas pausar o cancelar?</Heading>
            <Text style={s.text}>
              Gestiónala desde Ajustes → Suscripción.
              Si cancelas antes de que termine la prueba, no se cobra nada.
            </Text>
            <Section style={s.buttonContainer}>
              <Button href={manageUrl} style={s.button}>
                Gestionar mi suscripción
              </Button>
            </Section>
            <Hr style={s.hr} />
            <Text style={s.small}>
              ¿Dudas sobre tu plan o tus resultados? Responde a este correo y te ayudamos.
            </Text>
          </Section>
          <Section style={s.footer}>
            <Text style={s.footerText}>— El equipo de Autopilot</Text>
          </Section>
        </Container>
      </Body>
    </Html>
  )
}

export const template = {
  component: TrialEndingEmail,
  subject: (data: Record<string, unknown>) =>
    Number(data?.daysLeft ?? 2) <= 1
      ? 'Tu prueba gratuita termina mañana'
      : `Tu prueba gratuita termina en ${data?.daysLeft ?? 2} días`,
  displayName: 'Recordatorio fin de prueba',
  previewData: {
    name: 'Juan',
    daysLeft: 2,
    manageUrl: 'https://autopilotplan.com/dashboard?section=settings',
  },
} satisfies TemplateEntry
