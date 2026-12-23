import { config } from '../../app/config';
import { loggedFetch } from '../../features/feedback/logbuffer';
import { hasUnsavedWork } from './unsaved';
import { SessionManager, gateFor, type SessionSnapshot } from './manager';
import type { Gate, Me } from './types';

export type { Gate, Me, Role } from './types';
export { ApiError, fieldMessage, problemMessage } from './problem';
export { gateFor } from './manager';

export const session = $state<SessionSnapshot & { gate: Gate; signedOutReason: string | null; reauth: boolean }>({
  status: 'unknown',
  me: null,
  gate: null,
  signedOutReason: null,
  reauth: false,
});

function channel(): BroadcastChannel | null {
  return typeof BroadcastChannel === 'undefined' ? null : new BroadcastChannel('sb-session');
}

export const manager = new SessionManager({
  transport: { apiUrl: config.apiUrl, fetch: loggedFetch((input, init) => fetch(input, init)) },
  locks: typeof navigator !== 'undefined' && 'locks' in navigator ? navigator.locks : null,
  channel: channel(),
  hasUnsavedWork,
  onChange: (next) => {
    session.reauth = next.reauth === true;
    session.status = next.status;
    session.me = next.me;
    session.gate = gateFor(next.me);
    if (next.status === 'authenticated') session.signedOutReason = null;
  },
  onSignedOut: (reason) => {
    session.signedOutReason = reason;
  },
});

export function getAccessToken(): string | null {
  return manager.accessToken;
}

export function isAdmin(me: Me | null = session.me): boolean {
  return me?.role === 'admin';
}

export function authorizedFetch(input: string, init?: RequestInit): Promise<Response> {
  return manager.authorizedFetch(input, init);
}
