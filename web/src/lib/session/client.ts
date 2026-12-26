import { ApiError, readProblem } from './problem';
import type { Me, MfaChallenge, RecoverRequest, RegisterRequest, ResubmitRequest, TokenPair } from './types';

export const REQUESTED_WITH = 'sauvbusard';
export const LOCK_NAME = 'sb-refresh';
export const CHANNEL_NAME = 'sb-session';

export interface Transport {
  apiUrl: string;
  fetch: typeof fetch;
}

export type LoginResult = { kind: 'session'; pair: TokenPair } | { kind: 'mfa'; challenge: MfaChallenge };

export function isChallenge(body: TokenPair | MfaChallenge): body is MfaChallenge {
  return (body as MfaChallenge).mfa_required === true;
}

export async function call<T>(
  t: Transport,
  path: string,
  init: { method?: string; body?: unknown; token?: string | null; cookie?: boolean; signal?: AbortSignal } = {},
): Promise<T> {
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (init.body !== undefined) headers['Content-Type'] = 'application/json';
  if (init.token) headers.Authorization = `Bearer ${init.token}`;
  if (init.cookie) headers['X-Requested-With'] = REQUESTED_WITH;
  let response: Response;
  try {
    response = await t.fetch(`${t.apiUrl}${path}`, {
      method: init.method ?? 'GET',
      headers,
      body: init.body === undefined ? undefined : JSON.stringify(init.body),
      credentials: init.cookie ? 'include' : 'omit',
      signal: init.signal,
    });
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') throw e;
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  if (response.status === 204) return undefined as T;
  return (await response.json()) as T;
}

export const authApi = {
  login: (t: Transport, login: string, password: string, remember = false) =>
    call<TokenPair | MfaChallenge>(t, '/auth/login', {
      method: 'POST',
      body: { login, password, session: 'web', remember },
      cookie: true,
    }),
  loginMfa: (t: Transport, mfaToken: string, code: string) =>
    call<TokenPair>(t, '/auth/login/mfa', { method: 'POST', body: { mfa_token: mfaToken, code }, cookie: true }),
  register: (t: Transport, req: RegisterRequest) =>
    call<TokenPair & { recovery_codes: string[] }>(t, '/auth/register', { method: 'POST', body: req }),
  recover: (t: Transport, req: RecoverRequest, remember = false) =>
    call<TokenPair | MfaChallenge>(t, '/auth/recover', { method: 'POST', body: { ...req, session: 'web', remember }, cookie: true }),
  refresh: (t: Transport) => call<TokenPair>(t, '/auth/refresh', { method: 'POST', cookie: true }),
  logout: (t: Transport) => call<void>(t, '/auth/logout', { method: 'POST', cookie: true }),
  revoke: (t: Transport, refreshToken: string) =>
    call<void>(t, '/auth/logout', { method: 'POST', body: { refresh_token: refreshToken } }),
  me: (t: Transport, token: string) => call<Me>(t, '/me', { token }),
  resubmit: (t: Transport, token: string, req: ResubmitRequest) => call<Me>(t, '/me/registration', { method: 'POST', body: req, token }),
};
