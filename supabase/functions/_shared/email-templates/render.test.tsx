import * as React from 'npm:react@18.3.1'
import { renderAsync } from 'npm:@react-email/components@0.0.22'
import { assert } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { EmailChangeEmail } from './email-change.tsx'
import { InviteEmail } from './invite.tsx'
import { MagicLinkEmail } from './magic-link.tsx'
import { ReauthenticationEmail } from './reauthentication.tsx'
import { RecoveryEmail } from './recovery.tsx'
import { SignupEmail } from './signup.tsx'

const confirmationUrl = 'https://autopilotplan.com/confirm'

const templates = [
  React.createElement(SignupEmail, {
    siteName: 'Autopilot',
    siteUrl: 'https://autopilotplan.com',
    recipient: 'user@example.com',
    confirmationUrl,
    token: '12345678',
  }),
  React.createElement(InviteEmail, {
    siteName: 'Autopilot',
    siteUrl: 'https://autopilotplan.com',
    confirmationUrl,
  }),
  React.createElement(MagicLinkEmail, { siteName: 'Autopilot', confirmationUrl }),
  React.createElement(RecoveryEmail, { siteName: 'Autopilot', confirmationUrl }),
  React.createElement(EmailChangeEmail, {
    siteName: 'Autopilot',
    oldEmail: 'old@example.com',
    email: 'new@example.com',
    newEmail: 'new@example.com',
    confirmationUrl,
  }),
  React.createElement(ReauthenticationEmail, { token: '123456' }),
]

Deno.test('authentication emails use the shared brand and preserve the full OTP', async () => {
  for (const [index, template] of templates.entries()) {
    const html = await renderAsync(template)
    assert(html.includes('>AP</p>'), `template ${index} is missing the centered brand mark`)
    assert(html.includes('#D8B25E'), `template ${index} is missing the canonical gold`)
    assert(html.includes('#0B0A0A'), `template ${index} is missing the titanium background`)
    assert(html.includes('#F7F5F3'), `template ${index} is missing primary text color`)
    assert(html.includes('#B1AEA9'), `template ${index} is missing secondary text color`)
    assert(html.includes('Inter'), `template ${index} is missing the Inter font stack`)
    assert(!html.includes('#E8BB73'), `template ${index} contains a legacy gold`)
    assert(!html.includes('#98989E'), `template ${index} contains a legacy muted color`)
    if (index === 0) assert(html.includes('12345678'), 'signup email truncated the eight-digit OTP')
  }
})
