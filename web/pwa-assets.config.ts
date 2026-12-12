// App icons for the home screen (CLAUDE.md §10), generated from public/favicon.svg:
//   npx pwa-assets-generator
// The generated PNGs are committed, so the build does not need the generator.
import { defineConfig, minimal2023Preset } from '@vite-pwa/assets-generator/config'

const ICON_BACKGROUND = '#2f6f5e'

export default defineConfig({
  headLinkOptions: { preset: '2023' },
  preset: {
    ...minimal2023Preset,
    // The SVG already has a margin around the house, so little extra padding is needed.
    maskable: { ...minimal2023Preset.maskable, padding: 0.12, resizeOptions: { background: ICON_BACKGROUND } },
    apple: { ...minimal2023Preset.apple, padding: 0, resizeOptions: { background: ICON_BACKGROUND } },
  },
  images: ['public/favicon.svg'],
})
