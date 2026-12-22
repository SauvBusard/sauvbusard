import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test, expect, type Page } from '@playwright/test';
import { PASSWORD, TOTP, installMock } from '../e2e/support/mock/mock.js';

const API = process.env.CSP_API_ORIGIN ?? 'https://api.csp.test';
const SNAPSHOT_DIR = join(import.meta.dirname, '..', 'fixtures', 'sample-snapshot');
const PHOTO = process.env.CSP_PHOTO ?? join(import.meta.dirname, '..', '..', 'qa', 'seed', 'images', 'harrier_1.jpg');
const TYPES: Record<string, string> = { '.csv': 'text/csv', '.json': 'application/json', '.geojson': 'application/geo+json' };
const STYLE = { version: 8, sources: {}, layers: [{ id: 'background', type: 'background', paint: { 'background-color': '#e8efe9' } }] };

interface Violation {
  where: string;
  detail: string;
}

const T = (page: Page, id: string) => page.getByTestId(id);

async function prepare(page: Page, violations: Violation[], options: { as?: string; loggedIn?: boolean } = {}) {
  await page.addInitScript(() => {
    document.addEventListener('securitypolicyviolation', (e) => {
      (window as unknown as { __csp: string[] }).__csp ??= [];
      (window as unknown as { __csp: string[] }).__csp.push(`${e.violatedDirective} ${e.blockedURI} ${e.sourceFile}:${e.lineNumber}`);
    });
    try {
      localStorage.setItem('sb.theme', 'light');
    } catch {}
  });
  page.on('console', (m) => {
    if (/Content Security Policy|Refused to|violates the following/i.test(m.text())) violations.push({ where: 'console', detail: m.text() });
  });
  page.on('pageerror', (e) => {
    if (/Content Security Policy|unsafe-eval|unsafe-inline/i.test(e.message)) violations.push({ where: 'pageerror', detail: e.message });
  });
  page.on('requestfailed', (r) => {
    if (/BLOCKED_BY_CSP/.test(r.failure()?.errorText ?? '')) violations.push({ where: 'request', detail: r.url() });
  });
  const mock = await installMock(page, { quiet: true, ...options });
  await page.route(`${API}/snapshot/**`, async (route) => {
    const name = new URL(route.request().url()).pathname.replace(/^.*\/snapshot\//, '');
    const ext = name.slice(name.lastIndexOf('.'));
    await route.fulfill({ status: 200, contentType: TYPES[ext] ?? 'application/octet-stream', body: readFileSync(join(SNAPSHOT_DIR, name)) });
  });
  await page.route('https://tiles.openfreemap.org/**', (route) => route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify(STYLE) }));
  await page.route('https://data.geopf.fr/**', (route) => route.abort('blockedbyclient'));
  return mock;
}

async function collect(page: Page, violations: Violation[]) {
  const events = await page.evaluate(() => (window as unknown as { __csp?: string[] }).__csp ?? []);
  for (const detail of events) violations.push({ where: 'securitypolicyviolation', detail });
}

async function signIn(page: Page, pseudonym: string, next: string, code?: string) {
  await page.goto(`/connexion?suite=${encodeURIComponent(next)}`);
  await T(page, 'auth.login.login').fill(pseudonym);
  await T(page, 'auth.login.password').fill(PASSWORD);
  await T(page, 'auth.login.submit').click();
  if (code) {
    await T(page, 'auth.mfa.code').fill(code);
    await T(page, 'auth.mfa.submit').click();
  }
  await expect(T(page, 'topbar.account')).toBeVisible();
}

async function report(page: Page, violations: Violation[]) {
  await collect(page, violations).catch(() => undefined);
  const unique = [...new Map(violations.map((v) => [`${v.where} ${v.detail}`, v])).values()];
  for (const v of unique) console.log(`CSP ${v.where}: ${v.detail}`);
  expect(unique).toEqual([]);
}

test.describe.configure({ mode: 'serial' });

test('politique de sécurité du contenu : routes publiques, carte, analyse, atelier SQL', async ({ page }) => {
  const violations: Violation[] = [];
  await prepare(page, violations, { loggedIn: false });
  try {
    await page.goto('/');
    await expect(page.locator('#app > *').first()).toBeVisible();

    await page.goto('/analyse');
    await expect(T(page, 'analysis.screen')).toBeVisible();
    await expect(T(page, 'analysis.tile.pairs_observed').locator('.value')).toHaveText(/^\d+$/);
    await expect(T(page, 'analysis.chart.phenology')).toBeVisible();
    await expect(T(page, 'analysis.map')).toBeVisible();
    const [png] = await Promise.all([page.waitForEvent('download'), T(page, 'analysis.chart.phenology.export_png').click()]);
    expect(png.suggestedFilename()).toMatch(/\.png$/);

    await page.goto('/analyse/phenologie');
    await expect(T(page, 'analysis.screen')).toBeVisible();

    await page.goto('/sql');
    await expect(T(page, 'sql.screen')).toBeVisible();
    await T(page, 'sql.examples').click();
    await T(page, 'sql.example.0').click();
    await T(page, 'sql.editor').locator('.cm-content').click();
    await page.keyboard.press('Control+Enter');
    await expect(T(page, 'sql.result.table')).toBeVisible();
  } finally {
    await report(page, violations);
  }
});

test('politique de sécurité du contenu : session, compte, administration, photo', async ({ page }) => {
  const violations: Violation[] = [];
  const mock = await prepare(page, violations, { loggedIn: false });
  try {
    await signIn(page, 'obs_alice', '/carte');
    await expect(T(page, 'ws.map')).toHaveAttribute('data-ready', 'true');
    await page.goto('/compte/securite');
    await expect(T(page, 'account.sessions')).toBeVisible();

    const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice');
    const target = mock.state.observations.find(
      (o: { id: string; author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at && !mock.state.photos.some((p: { observation_id: string }) => p.observation_id === o.id),
    );
    await page.goto(`/observations/${target.id}/modifier`);
    await T(page, 'upload.dropzone').locator('input[type=file]').setInputFiles(PHOTO);
    await expect(T(page, 'upload.item.0.status')).toContainText('Prêt', { timeout: 90_000 });
    await T(page, 'upload.item.0.retouch').click();
    await expect(T(page, 'editor.screen')).toBeVisible();
    await T(page, 'editor.done').click();
    await expect(T(page, 'editor.screen')).toBeHidden();
    await expect(T(page, 'upload.item.0.status')).toContainText('Prêt', { timeout: 90_000 });
    await T(page, 'entry.obs.save').click();
    await expect.poll(() => mock.state.photos.filter((p: { observation_id: string }) => p.observation_id === target.id).length).toBe(1);
    const sent = mock.state.photos.find((p: { observation_id: string }) => p.observation_id === target.id);
    expect((sent._full as Buffer).includes(Buffer.from([0xff, 0xc2]))).toBe(true);

    await page.goto(`/observations/${target.id}`);
    const thumb = T(page, 'panel.photo.0');
    await expect(thumb).toBeVisible();
    await expect.poll(() => thumb.locator('img').evaluate((img: HTMLImageElement) => img.naturalWidth)).toBeGreaterThan(0);
    await thumb.click();
    await expect(T(page, 'lightbox.image')).toBeVisible();
  } finally {
    await report(page, violations);
  }
});

test('politique de sécurité du contenu : administration', async ({ page }) => {
  const violations: Violation[] = [];
  await prepare(page, violations, { loggedIn: false });
  try {
    await signIn(page, 'admin_dan', '/admin', TOTP);
    await page.goto('/admin');
    await expect(T(page, 'admin.home.screen')).toBeVisible();
    await page.goto('/admin/journal?journal=acces&cible=nest');
    await expect(T(page, 'admin.audit.screen')).toBeVisible();

  } finally {
    await report(page, violations);
  }
});
