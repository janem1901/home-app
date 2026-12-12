/// <reference types="vitest/config" />
import { svelte } from '@sveltejs/vite-plugin-svelte'
import { defineConfig } from 'vite'

// GitHub Pages serves the app under /<repo-name>/ (CLAUDE.md §11).
export default defineConfig(({ command }) => ({
  base: command === 'build' ? '/home-app/' : '/',
  plugins: [svelte()],
  test: {
    include: ['src/**/*.test.ts'],
    environment: 'node',
  },
}))
