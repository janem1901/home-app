/// <reference types="vitest/config" />
import { svelte } from '@sveltejs/vite-plugin-svelte'
import { defineConfig } from 'vite'
import { VitePWA } from 'vite-plugin-pwa'

// GitHub Pages serves the app under /<repo-name>/ (CLAUDE.md §11).
export default defineConfig(({ command, isPreview }) => ({
  base: command === 'build' || isPreview ? '/home-app/' : '/',
  plugins: [
    svelte(),
    // App shell for offline start and «Zum Home-Bildschirm» (CLAUDE.md §10).
    // Data is not cached by the service worker: the lists live in IndexedDB.
    VitePWA({
      registerType: 'autoUpdate',
      injectRegister: 'auto',
      includeAssets: ['favicon.svg', 'favicon.ico', 'apple-touch-icon-180x180.png'],
      manifest: {
        // «B20» instead of «Home», which would clash with Apple's Home app on the iPhone.
        name: 'B20',
        short_name: 'B20',
        description: 'Klima, Einkauf, To-dos und Essensplan für unseren Haushalt',
        lang: 'de-CH',
        start_url: './#/heute',
        scope: './',
        display: 'standalone',
        background_color: '#f4f4f1',
        theme_color: '#f4f4f1',
        icons: [
          { src: 'pwa-64x64.png', sizes: '64x64', type: 'image/png' },
          { src: 'pwa-192x192.png', sizes: '192x192', type: 'image/png' },
          { src: 'pwa-512x512.png', sizes: '512x512', type: 'image/png' },
          { src: 'maskable-icon-512x512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: {
        globPatterns: ['**/*.{js,css,html,svg,png,ico,webmanifest}'],
        navigateFallback: 'index.html',
        cleanupOutdatedCaches: true,
      },
    }),
  ],
  test: {
    include: ['src/**/*.test.ts'],
    environment: 'node',
  },
}))
