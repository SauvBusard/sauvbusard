import { ApiError, type ApiInit } from '../../lib/api';
import type { Schema } from '../../lib/api/types';

export type SessionItem = Schema<'Session'>;
export type Call = <T>(path: string, init?: ApiInit) => Promise<T>;

export function sessionsApi(call: Call) {
  return {
    list: (signal?: AbortSignal) => call<SessionItem[]>('/me/sessions', { signal }),
    revoke: (id: string) => call<void>(`/me/sessions/${encodeURIComponent(id)}`, { method: 'DELETE' }),
  };
}

export function deviceLabel(session: SessionItem): string {
  if (session.device) return session.device;
  return session.web ? 'Navigateur web' : 'Appareil inconnu';
}

export function orderSessions(list: readonly SessionItem[]): SessionItem[] {
  return [...list].sort((a, b) => Number(b.current) - Number(a.current) || b.last_used_at.localeCompare(a.last_used_at));
}

export function otherSessions(list: readonly SessionItem[]): SessionItem[] {
  return list.filter((s) => !s.current);
}

export interface RevokeOutcome {
  revoked: number;
  failed: number;
}

export async function revokeAll(list: readonly SessionItem[], revoke: (id: string) => Promise<void>): Promise<RevokeOutcome> {
  let revoked = 0;
  let failed = 0;
  for (const session of list) {
    try {
      await revoke(session.id);
      revoked++;
    } catch (error) {
      if (error instanceof ApiError && error.status === 404) revoked++;
      else failed++;
    }
  }
  return { revoked, failed };
}

export function revokedMessage(outcome: RevokeOutcome): string {
  const { revoked, failed } = outcome;
  if (failed === 0) return revoked === 1 ? 'Session déconnectée.' : `${revoked} sessions déconnectées.`;
  if (revoked === 0) return failed === 1 ? 'La session n’a pas pu être déconnectée.' : `${failed} sessions n’ont pas pu être déconnectées.`;
  return `${revoked} déconnectée${revoked > 1 ? 's' : ''}, ${failed} en échec.`;
}
