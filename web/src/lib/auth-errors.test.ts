import { describe, expect, it } from 'vitest'
import { authErrorMessage, isPlausibleCode, normaliseCode } from './auth-errors'

describe('authErrorMessage', () => {
  it('explains wrong or expired codes', () => {
    expect(authErrorMessage({ code: 'otp_expired' })).toContain('falsch oder abgelaufen')
  })

  it('explains rate limits by code and by status', () => {
    expect(authErrorMessage({ code: 'over_email_send_rate_limit' })).toContain('Zu viele')
    expect(authErrorMessage({ status: 429 })).toContain('Zu viele')
  })

  it('explains addresses without an account', () => {
    expect(authErrorMessage({ code: 'otp_disabled' })).toContain('nicht freigeschaltet')
  })

  it('falls back to the original message', () => {
    expect(authErrorMessage({ message: 'boom' })).toBe('Anmeldung fehlgeschlagen: boom')
  })
})

describe('codes', () => {
  it('removes spaces', () => {
    expect(normaliseCode(' 123 456 ')).toBe('123456')
  })

  it('accepts 6 to 10 digits only', () => {
    expect(isPlausibleCode('123456')).toBe(true)
    expect(isPlausibleCode('1234567890')).toBe(true)
    expect(isPlausibleCode('12345')).toBe(false)
    expect(isPlausibleCode('12a456')).toBe(false)
  })
})
