import { defineConfig, devices } from '@playwright/test'

export default defineConfig({
  testDir: '.',
  testMatch: '*.spec.ts',
  outputDir: '.dist-pw',
  workers: 1,
  retries: 0,
  timeout: 180_000,
  reporter: [['list']],
  use: {
    ...devices['Desktop Chrome'],
    baseURL: 'http://127.0.0.1:4179'
  },
  webServer: {
    command: 'pnpm exec vite build --config wasm/jpegli/test/vite.config.mts && pnpm exec vite preview --config wasm/jpegli/test/vite.config.mts',
    cwd: '../../..',
    url: 'http://127.0.0.1:4179/wasm/jpegli/test/harness.html',
    reuseExistingServer: false,
    timeout: 120_000
  }
})
