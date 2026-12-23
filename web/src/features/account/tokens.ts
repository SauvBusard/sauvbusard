import { ApiError, type ApiInit } from '../../lib/api';
import { problemMessage } from '../../lib/session/problem';
import type { Confirmation } from './security';

export type TokenScope = 'read' | 'write';

export interface AccessToken {
  id: string;
  name: string;
  created_at: string;
  expires_at: string;
  last_used_at: string | null;
  scopes?: TokenScope[];
}

export interface CreatedToken extends Omit<AccessToken, 'last_used_at'> {
  token: string;
}

export type Call = <T>(path: string, init?: ApiInit) => Promise<T>;

export const MAX_TOKENS = 5;
export const NAME_MAX = 60;
export const EXPIRY_CHOICES = [
  { value: '30', label: '30 jours' },
  { value: '90', label: '90 jours' },
  { value: '365', label: '1 an' },
];

export function tokensApi(call: Call) {
  return {
    list: (signal?: AbortSignal) => call<AccessToken[]>('/me/tokens', { signal }),
    create: (name: string, days: number, c: Confirmation, write = false) =>
      call<CreatedToken>('/me/tokens', {
        method: 'POST',
        body: { name: name.trim(), expires_in_days: days, scopes: write ? ['read', 'write'] : ['read'], password: c.password, ...(c.code ? { code: c.code.replace(/\s+/g, '') } : {}) },
      }),
    revoke: (id: string) => call<void>(`/me/tokens/${encodeURIComponent(id)}`, { method: 'DELETE' }),
  };
}

export function canWrite(token: Pick<AccessToken, 'scopes'>): boolean {
  return token.scopes?.includes('write') ?? false;
}

export function isActive(token: AccessToken, now = Date.now()): boolean {
  return Date.parse(token.expires_at) > now;
}

export function activeCount(list: readonly AccessToken[], now = Date.now()): number {
  return list.filter((t) => isActive(t, now)).length;
}

export function validName(name: string): boolean {
  const n = name.trim();
  return n.length >= 1 && n.length <= NAME_MAX;
}

export function createMessage(error: unknown): string {
  if (error instanceof ApiError && error.status === 409) return `Vous avez déjà ${MAX_TOKENS} jetons actifs : révoquez-en un avant d’en créer un nouveau.`;
  return problemMessage(error);
}
