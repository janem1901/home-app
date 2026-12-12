// User-facing messages for Supabase Auth errors during the one-time-code login.

export interface AuthErrorLike {
  code?: string
  status?: number
  message?: string
}

export function authErrorMessage(error: AuthErrorLike): string {
  switch (error.code) {
    case 'otp_expired':
      return 'Der Code ist falsch oder abgelaufen. Fordere einen neuen an.'
    case 'over_email_send_rate_limit':
    case 'over_request_rate_limit':
      return 'Zu viele Versuche. Bitte warte einen Moment und versuche es dann erneut.'
    case 'otp_disabled':
    case 'signup_disabled':
    case 'user_not_found':
      return 'Diese E-Mail-Adresse ist für die App nicht freigeschaltet.'
    case 'email_address_invalid':
    case 'validation_failed':
      return 'Bitte gib eine gültige E-Mail-Adresse ein.'
  }
  if (error.status === 429) {
    return 'Zu viele Versuche. Bitte warte einen Moment und versuche es dann erneut.'
  }
  if (error.status === 0 || error.message?.toLowerCase().includes('fetch')) {
    return 'Keine Verbindung. Bitte prüfe die Internetverbindung.'
  }
  return `Anmeldung fehlgeschlagen${error.message ? `: ${error.message}` : '.'}`
}

/** Normalises user input: trims, removes spaces in codes copied from e-mails. */
export function normaliseCode(input: string): string {
  return input.replace(/\s+/g, '')
}

export function isPlausibleCode(code: string): boolean {
  return /^\d{6,10}$/.test(code)
}
