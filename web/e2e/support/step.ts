import { test as base, expect } from '@playwright/test'
import { appendFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'

type StepBody = () => Promise<void>
export type StepFn = {
  (id: string, title: string, fn?: StepBody): Promise<void>
  bug: (id: string, title: string, bug: string, fn: StepBody) => Promise<void>
}

const runDir = process.env.QA_RUN_DIR ?? join(process.cwd(), 'artifacts', 'local')
const clean = (e: unknown) => (e instanceof Error ? e.message : String(e)).replace(/\u001b\[[0-9;]*m/g, '')

export const test = base.extend<{ step: StepFn }>({
  step: async ({ page }, use, testInfo) => {
    const target = testInfo.project.name.replace(/-(mock|chrome)$/, '')
    const dir = join(runDir, target)
    mkdirSync(dir, { recursive: true })
    const record = async (id: string, title: string, status: 'pass' | 'fail' | 'skip', started: number, error: string | null) => {
      const shot = `${target}/${id}.png`
      try {
        await page.screenshot({ path: join(runDir, shot), fullPage: false })
      } catch {}
      appendFileSync(dir + '/steps.jsonl', JSON.stringify({ id, target, title, status, duration_ms: Date.now() - started, screenshot: shot, error }) + '\n')
    }
    const step = (async (id: string, title: string, fn?: StepBody) => {
      const started = Date.now()
      let error: string | null = null
      try {
        if (fn) await fn()
      } catch (e) {
        error = clean(e)
      }
      await record(id, title, error ? 'fail' : 'pass', started, error)
      if (error) throw new Error(`${id} ${title}: ${error}`)
    }) as StepFn
    step.bug = async (id, title, bug, fn) => {
      const started = Date.now()
      let failure: string | null = null
      try {
        await fn()
      } catch (e) {
        failure = clean(e)
      }
      if (failure === null) {
        const error = `bug connu ${bug} corrigé : retirer step.bug`
        await record(id, title, 'fail', started, error)
        throw new Error(`${id} ${title}: ${error}`)
      }
      await record(id, title, 'skip', started, `bug connu ${bug} : ${failure.split('\n')[0]}`)
    }
    await use(step)
  }
})

export { expect }
