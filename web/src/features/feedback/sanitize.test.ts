import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { MAX_LINE_CHARS, MAX_LINES, sanitizeLine, sanitizeLogs, sanitizeText } from './sanitize';

const fixture = JSON.parse(readFileSync(resolve(__dirname, '../../../../qa/fixtures/feedback/sanitize.json'), 'utf8')) as {
  names: string[];
  cases: { name: string; input: string; expected: string; mode?: 'logs' | 'text' }[];
};

describe('sanitizeLogs (jeu partagé)', () => {
  for (const c of fixture.cases) {
    it(c.name, () => expect((c.mode === 'text' ? sanitizeText : sanitizeLogs)(c.input, fixture.names)).toBe(c.expected));
  }
});

describe('sanitizeLogs', () => {
  it('keeps the last 300 lines', () => {
    const raw = Array.from({ length: 400 }, (_, i) => `ligne ${i} ${i % 2 ? 'impaire' : 'paire'}\n`).join('');
    const lines = sanitizeLogs(raw).split('\n');
    expect(lines).toHaveLength(MAX_LINES);
    expect(lines[0]).toBe('ligne 100 paire');
    expect(lines.at(-1)).toBe('ligne 399 impaire');
  });

  it('truncates long lines by code point', () => {
    expect(Array.from(sanitizeLine('a '.repeat(400))).length).toBe(MAX_LINE_CHARS);
  });

  it('never leaks adversarial secrets', () => {
    const raw = [
      'GET /api/v1/observations/0190f2a4-1b2c-7d3e-8f40-123456789abc?bbox=5.8,48.5,6.2,48.8 200 15 ms',
      'POST /api/v1/auth/login 401 {"login":"obs_alice","password":"Busard-QA-2026!"}',
      'Authorization:Bearer eyJhbGciOiJIUzI1NiJ9.e30.x',
      'pos=48.68123;5.89456 by obs_alice',
      'sbp_0123456789abcdefABCDEF token=abc',
    ].join('\n');
    const out = sanitizeLogs(raw, ['obs_alice']);
    for (const leak of ['0190f2a4', 'bbox', '48.68', '5.89', 'Busard-QA', 'eyJ', 'sbp_', 'obs_alice', 'token=abc']) expect(out).not.toContain(leak);
  });

  it('accepts names with regex characters', () => {
    expect(sanitizeLine('vu par a.b+c (x)', ['a.b+c (x)'])).toBe('vu par <pseudo>');
  });
});
