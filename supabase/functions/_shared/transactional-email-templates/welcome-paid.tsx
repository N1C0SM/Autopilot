/// <reference types="npm:@types/react@18.3.1" />
import * as React from 'npm:react@18.3.1'
import { Body, Button, Container, Head, Heading, Hr, Html, Preview, Section, Text, Img } from 'npm:@react-email/components@0.0.22'
import { email as s } from '../email-styles.ts'
import type { TemplateEntry } from './registry.ts'

interface WelcomePaidProps {
  name?: string
  dashboardUrl?: string
}

const WelcomePaidEmail = ({ name, dashboardUrl = 'https://autopilotplan.com/dashboard' }: WelcomePaidProps) => (
  <Html lang="es" dir="ltr">
    <Head>
        <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Big+Shoulders+Display:wght@800&display=swap" />
      </Head>
    <Preview>Pago confirmado · Tu plan personalizado se está preparando</Preview>
    <Body style={s.main}>
      <Container style={s.container}>
        <Section style={s.header}>
          <Img src="https://autopilotplan.com/email/ap-mark.png" width="44" height="24" alt="Autopilot" style={s.logoImg} />
          <Text style={s.logo}>Autopilot</Text>
        </Section>
        <Section style={s.body}>
          <Heading style={s.h1}>
            {name ? `Bienvenido, ${name}.` : 'Bienvenido a Autopilot.'}
          </Heading>
          <Text style={s.text}>
            Hemos recibido tu pago correctamente. Ya formas parte de Autopilot.
          </Text>
          <Text style={s.text}>
            Tu plan de <strong>entrenamiento + nutrición</strong> personalizado se está
            generando ahora mismo según tu cuestionario. En cuanto esté listo recibirás
            un aviso en la app.
          </Text>
          <Section style={s.buttonContainer}>
            <Button href={dashboardUrl} style={s.button}>
              Abrir mi plan
            </Button>
          </Section>
          <Hr style={s.hr} />
          <Heading as="h2" style={s.h2}>Qué pasa ahora</Heading>
          <Text style={s.text}>
            1. Abre la app y mira tu sesión de hoy y tus comidas.<br />
            2. Registra cada serie: Autopilot ajusta tu progresión solo.<br />
            3. ¿Dudas? Responde a este correo y te ayudamos.
          </Text>
        </Section>
        <Section style={s.footer}>
          <Text style={s.footerText}>
            Tu suscripción es mensual sin permanencia. Cancela en cualquier momento
            desde Ajustes → Mi plan.
          </Text>
        </Section>
      </Container>
    </Body>
  </Html>
)

export const template = {
  component: WelcomePaidEmail,
  subject: 'Bienvenido a Autopilot · Tu plan se está preparando',
  displayName: 'Bienvenida post-pago',
  previewData: { name: 'Juan', dashboardUrl: 'https://autopilotplan.com/dashboard' },
} satisfies TemplateEntry
