import { test as base, expect } from '@playwright/test'
import { appendFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'

export type StepFn = (id: string, title: string, fn?: () => Promise<void>) => Promise<void>

const runDir = process.env.QA_RUN_DIR ?? join(process.cwd(), 'artifacts', 'local')

export const test = base.extend<{ step: StepFn }>({
  step: async ({ page }, use, testInfo) => {
    const target = testInfo.project.name
    const dir = join(runDir, target)
    mkdirSync(dir, { recursive: true })
    const step: StepFn = async (id, title, fn) => {
      const started = Date.now()
      let error: string | null = null
      try {
        if (fn) await fn()
      } catch (e) {
        error = (e instanceof Error ? e.message : String(e)).replace(/\u001b\[[0-9;]*m/g, '')
      }
      const shot = `${target}/${id}.png`
      try {
        await page.screenshot({ path: join(runDir, shot), fullPage: false })
      } catch {}
      appendFileSync(
        join(dir, 'steps.jsonl'),
        JSON.stringify({ id, target, title, status: error ? 'fail' : 'pass', duration_ms: Date.now() - started, screenshot: shot, error }) + '\n'
      )
      if (error) throw new Error(`${id} ${title}: ${error}`)
    }
    await use(step)
  }
})

export { expect }
