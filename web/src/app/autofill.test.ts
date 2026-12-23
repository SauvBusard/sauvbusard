import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const root = new URL('..', import.meta.url).pathname;
const read = (rel: string) => readFileSync(join(root, rel), 'utf8');

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? walk(path) : [path];
  });
}

describe('password manager autofill', () => {
  it('names the login fields with username and current-password tokens', () => {
    const login = read('features/auth/LoginPage.svelte');
    expect(login).toMatch(/id="username"\s+name="username"\s+autocomplete="username"/);
    expect(login).toMatch(/id="current-password"\s+name="password"\s+autocomplete="current-password"/);
    expect(login).toContain('<Button type="submit"');
  });

  it('gives every new password field the new-password token and the server password rules', () => {
    for (const file of ['features/auth/RegisterPage.svelte', 'features/auth/RecoverPage.svelte', 'features/account/PasswordCard.svelte']) {
      const src = read(file);
      const fields = src.match(/autocomplete="new-password"[^\n]*(\n[^\n<]*)?/g) ?? [];
      expect(fields.length, file).toBeGreaterThan(0);
      for (const f of fields) expect(f, file).toContain('passwordrules={PASSWORD_RULES}');
    }
  });

  it('tells the manager which account a password change or a second factor belongs to', () => {
    for (const file of ['features/account/PasswordCard.svelte', 'features/account/MfaCard.svelte', 'features/auth/LoginPage.svelte', 'app/ReauthDialog.svelte', 'features/auth/gates/DeletionGate.svelte']) {
      expect(read(file), file).toContain('<AccountHint');
    }
    const hint = read('lib/ui/AccountHint.svelte');
    expect(hint).toContain('name="username"');
    expect(hint).toContain('autocomplete="username"');
    expect(hint).toContain('class="sr-only"');
    expect(hint).not.toMatch(/display:\s*none|\shidden[\s>]/);
  });

  it('collects the TOTP code in one numeric one-time-code input', () => {
    const otp = read('lib/ui/OtpField.svelte');
    for (const attr of ['name="totp"', 'autocomplete="one-time-code"', 'inputmode="numeric"', 'pattern="[0-9]*"', 'maxlength={OTP_LENGTH}', 'onpaste=', 'requestSubmit()']) {
      expect(otp).toContain(attr);
    }
    const login = read('features/auth/LoginPage.svelte');
    expect(login).toContain('<OtpField');
    expect(login).toMatch(/name="recovery"\s+autocomplete="off"/);
  });

  it('never splits a code into several inputs', () => {
    const offenders = walk(root).filter((f) => f.endsWith('.svelte') && (readFileSync(f, 'utf8').match(/autocomplete="one-time-code"/g)?.length ?? 0) > 1);
    expect(offenders).toEqual([]);
  });

  it('offers the otpauth link to password managers during 2FA setup', () => {
    const mfa = read('features/account/MfaCard.svelte');
    expect(mfa).toContain('href={setup.otpauth_uri}');
    expect(mfa).toContain('Ajouter à mon gestionnaire');
    expect(mfa).toContain('groupSecret(setup.secret)');
  });
});
