/// <reference types="npm:@types/react@18.3.1" />

import * as React from 'npm:react@18.3.1'
import { Section, Text } from 'npm:@react-email/components@0.0.22'
import { email as s } from './email-styles.ts'

export const EmailBrandMark = () => (
  <Section style={s.header}>
    <Text style={s.logo}>AP</Text>
  </Section>
)
