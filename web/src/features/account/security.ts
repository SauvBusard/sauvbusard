import type { ApiInit } from '../../lib/api';
import type { TokenPair } from '../../lib/session/types';

import { passwordStatus } from '../auth/credentials';

export type Call = <T>(path: string, init?: ApiInit) => Promise<T>;

export interface TotpSetup {
  secret: string;
  otpauth_uri: string;
}

export interface Confirmation {
  password: string;
  code?: string;
}

const withCode = (c: Confirmation) => ({ password: c.password, ...(c.code ? { code: c.code.replace(/\s+/g, '') } : {}) });

export function securityApi(call: Call) {
  return {
    setup: (password: string) => call<TotpSetup>('/me/2fa/setup', { method: 'POST', body: { password } }),
    enable: async (code: string) =>
      (await call<{ recovery_codes: string[] }>('/me/2fa/enable', { method: 'POST', body: { code: code.replace(/\s+/g, '') } })).recovery_codes,
    disable: (c: Confirmation) => call<void>('/me/2fa/disable', { method: 'POST', body: withCode(c) }),
    regenerate: async (c: Confirmation) =>
      (await call<{ recovery_codes: string[] }>('/me/recovery-codes', { method: 'POST', body: withCode(c) })).recovery_codes,
    changePassword: (current: string, next: string) =>
      call<TokenPair>('/me/password', { method: 'POST', body: { current_password: current, new_password: next } }),
  };
}

export function validTotpCode(code: string): boolean {
  return /^[0-9]{6}$/.test(code.replace(/\s+/g, ''));
}

export function passwordProblem(next: string, confirm: string): string | null {
  const status = passwordStatus(next.length, true);
  if (status.failed) return status.message;
  if (confirm !== next) return 'Les deux mots de passe ne correspondent pas.';
  return null;
}
