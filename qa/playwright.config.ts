import { defineConfig, devices } from '@playwright/test'
import { join } from 'node:path'

const runDir = process.env.QA_RUN_DIR ?? join(__dirname, 'artifacts', 'local')

const chromium = {
  ...devices['Desktop Chrome'],
  viewport: { width: 1440, height: 900 },
  baseURL: process.env.QA_WEB_URL ?? 'http://127.0.0.1:8789',
  launchOptions: { args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] }
}

export default defineConfig({
  testDir: '../web/e2e',
  testMatch: '**/*.spec.ts',
  outputDir: join(runDir, 'pw-output'),
  workers: 1,
  fullyParallel: false,
  retries: 0,
  timeout: 90_000,
  expect: { timeout: 10_000 },
  reporter: [['list'], ['json', { outputFile: process.env.QA_PW_JSON ?? join(runDir, 'playwright.json') }]],
  use: {
    acceptDownloads: true,
    actionTimeout: 15_000,
    navigationTimeout: 30_000,
    trace: 'off',
    screenshot: 'off',
    locale: 'fr-FR',
    timezoneId: 'Europe/Paris'
  },
  projects: [
    {
      name: 'web-app',
      grep: /@web-app/,
      use: {
        ...devices['Pixel 7'],
        baseURL: process.env.QA_WEB_APP_URL ?? 'http://127.0.0.1:8788',
        permissions: ['geolocation'],
        geolocation: { latitude: 48.68, longitude: 5.89, accuracy: 8 },
        launchOptions: chromium.launchOptions
      }
    },
    {
      name: 'web',
      grep: /@web(?![-\w])/,
      use: chromium
    },
    {
      name: 'web-mock',
      grep: /@web-mock/,
      use: chromium
    },
    {
      name: 'web-chrome',
      grep: /@web-chrome/,
      use: { ...chromium, channel: 'chrome' }
    }
  ]
})
