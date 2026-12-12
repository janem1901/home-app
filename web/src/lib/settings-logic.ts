// ntfy topics act as passwords: whoever knows one can read along (CLAUDE.md §8).
// Same rule as the check constraint on notification_settings.ntfy_topic.
const TOPIC_PATTERN = /^[A-Za-z0-9_-]{20,64}$/
const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'

export function isValidTopic(topic: string): boolean {
  return TOPIC_PATTERN.test(topic)
}

/** A random topic of 24 letters and digits (about 140 bits). */
export function generateTopic(randomBytes: (length: number) => Uint8Array = defaultRandomBytes): string {
  const bytes = randomBytes(24)
  // 62 letters: a small bias of the modulo does not matter at this length.
  return Array.from(bytes, (byte) => ALPHABET[byte % ALPHABET.length]).join('')
}

function defaultRandomBytes(length: number): Uint8Array {
  return crypto.getRandomValues(new Uint8Array(length))
}

export function isValidDisplayName(name: string): boolean {
  const trimmed = name.trim()
  return trimmed.length >= 1 && trimmed.length <= 50
}
