import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { passwordProblem, securityApi, validTotpCode, type Call } from './security';

const SECRET = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
const CODES = ['AAAA-1111', 'BBBB-2222', 'CCCC-3333', 'DDDD-4444', 'EEEE-5555', 'FFFF-6666', 'GGGG-7777', 'HHHH-8888', 'JJJJ-9999', 'KKKK-0000'];

function fakeCall(): Call {
  return (async (path: string) => {
    if (path === '/me/2fa/setup') return { secret: SECRET, otpauth_uri: `otpauth://totp/SauvBusard:obs_alice?secret=${SECRET}&issuer=SauvBusard` };
    if (path === '/me/2fa/enable' || path === '/me/recovery-codes') return { recovery_codes: CODES };
    return undefined;
  }) as Call;
}

describe('secrets de la double authentification', () => {
  const written: string[] = [];
  const logged: string[] = [];
  const store = () => ({
    setItem: (k: string, v: string) => written.push(`${k}=${v}`),
    getItem: () => null,
    removeItem: () => undefined,
    clear: () => undefined,
    key: () => null,
    length: 0,
  });

  beforeEach(() => {
    written.length = 0;
    logged.length = 0;
    vi.stubGlobal('localStorage', store());
    vi.stubGlobal('sessionStorage', store());
    for (const level of ['log', 'info', 'warn', 'error', 'debug'] as const) {
      vi.spyOn(console, level).mockImplementation((...args: unknown[]) => void logged.push(args.map(String).join(' ')));
    }
  });
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
  });

  it('n’écrit ni la clé ni les codes de secours dans le stockage ou les journaux', async () => {
    const api = securityApi(fakeCall());
    const setup = await api.setup('mot-de-passe-fictif');
    const codes = await api.enable('123 456');
    const regenerated = await api.regenerate({ password: 'mot-de-passe-fictif', code: '654321' });
    expect(setup.secret).toBe(SECRET);
    expect(codes).toEqual(CODES);
    expect(regenerated).toEqual(CODES);
    const everything = [...written, ...logged].join('\n');
    expect(everything).not.toContain(SECRET);
    for (const code of CODES) expect(everything).not.toContain(code);
    expect(written).toEqual([]);
    expect(logged).toEqual([]);
  });

  it('retire les espaces du code saisi', async () => {
    const calls: unknown[] = [];
    const api = securityApi((async (path: string, init: unknown) => {
      calls.push([path, init]);
      return { recovery_codes: CODES };
    }) as Call);
    await api.enable('123 456');
    expect(calls[0]).toEqual(['/me/2fa/enable', { method: 'POST', body: { code: '123456' } }]);
  });

  it('aucun fichier du compte ne touche au stockage, aux cookies ou à la console', () => {
    const dir = __dirname;
    const allowed = new Set(['seen.ts', 'security.test.ts']);
    const forbidden = /localStorage|sessionStorage|indexedDB|document\.cookie|console\.|caches\./;
    for (const file of readdirSync(dir)) {
      if (!/\.(ts|svelte)$/.test(file) || allowed.has(file)) continue;
      expect(readFileSync(join(dir, file), 'utf8'), file).not.toMatch(forbidden);
    }
  });

  it('seen.ts ne stocke que l’horodatage du dernier événement lu', () => {
    const source = readFileSync(join(__dirname, 'seen.ts'), 'utf8');
    expect(source.match(/setItem/g)).toHaveLength(1);
    expect(source).not.toMatch(/secret|recovery|code/i);
  });
});

describe('validation', () => {
  it('accepte un code à 6 chiffres avec ou sans espace', () => {
    expect(validTotpCode('123456')).toBe(true);
    expect(validTotpCode('123 456')).toBe(true);
    expect(validTotpCode('12345')).toBe(false);
    expect(validTotpCode('abcdef')).toBe(false);
  });

  it('contrôle le nouveau mot de passe', () => {
    expect(passwordProblem('court', 'court')).toBe('Encore 5 caractères');
    expect(passwordProblem('a'.repeat(129), 'a'.repeat(129))).toBe('128 caractères maximum (129 saisis)');
    expect(passwordProblem('assez-long-mdp', 'autre-chose-1')).toMatch(/correspondent/);
    expect(passwordProblem('assez-long-mdp', 'assez-long-mdp')).toBeNull();
  });
});
