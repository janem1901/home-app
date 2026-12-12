import { describe, expect, it } from 'vitest'
import { generateTopic, isValidDisplayName, isValidTopic } from './settings-logic'

describe('ntfy topic', () => {
  it('requires 20 to 64 letters, digits, _ or -', () => {
    expect(isValidTopic('abcdefghij0123456789')).toBe(true)
    expect(isValidTopic('home_app-jonas-2026-xyz')).toBe(true)
    expect(isValidTopic('zu-kurz')).toBe(false)
    expect(isValidTopic('mit leerzeichen 0123456789')).toBe(false)
    expect(isValidTopic('a'.repeat(65))).toBe(false)
  })

  it('generates valid random topics', () => {
    const topic = generateTopic()
    expect(topic).toHaveLength(24)
    expect(isValidTopic(topic)).toBe(true)
    expect(generateTopic()).not.toBe(topic)
  })

  it('maps random bytes to letters and digits', () => {
    expect(generateTopic((length) => new Uint8Array(length))).toBe('A'.repeat(24))
  })
})

describe('display name', () => {
  it('accepts 1 to 50 characters', () => {
    expect(isValidDisplayName(' Jonas ')).toBe(true)
    expect(isValidDisplayName('   ')).toBe(false)
    expect(isValidDisplayName('x'.repeat(51))).toBe(false)
  })
})
