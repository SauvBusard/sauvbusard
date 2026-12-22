import { describe, expect, it, vi } from 'vitest';
import { ApiError } from '../../lib/api';
import { deviceLabel, orderSessions, otherSessions, revokeAll, revokedMessage, sessionsApi, type Call, type SessionItem } from './sessions';

const make = (id: string, over: Partial<SessionItem> = {}): SessionItem => ({
  id,
  current: false,
  device: 'Firefox sur Linux',
  web: true,
  created_at: '2026-12-01T08:00:00Z',
  last_used_at: '2026-12-20T08:00:00Z',
  ...over,
});

describe('sessions', () => {
  it('puts the current session first, then the most recently used', () => {
    const list = [make('a', { last_used_at: '2026-12-10T00:00:00Z' }), make('b', { last_used_at: '2026-12-21T00:00:00Z' }), make('c', { current: true, last_used_at: '2026-12-01T00:00:00Z' })];
    expect(orderSessions(list).map((s) => s.id)).toEqual(['c', 'b', 'a']);
    expect(otherSessions(list).map((s) => s.id)).toEqual(['a', 'b']);
  });

  it('labels devices without inventing details', () => {
    expect(deviceLabel(make('a'))).toBe('Firefox sur Linux');
    expect(deviceLabel(make('a', { device: null }))).toBe('Navigateur web');
    expect(deviceLabel(make('a', { device: null, web: false }))).toBe('Appareil inconnu');
  });

  it('calls the contract routes', async () => {
    const call = vi.fn(async () => undefined) as unknown as Call;
    await sessionsApi(call).revoke('s/1');
    expect(call).toHaveBeenCalledWith('/me/sessions/s%2F1', { method: 'DELETE' });
  });

  it('revokes every other session with one pass, counting 404 as done', async () => {
    const revoke = vi.fn(async (id: string) => {
      if (id === 'gone') throw new ApiError(404, null);
      if (id === 'bad') throw new ApiError(500, null);
    });
    const outcome = await revokeAll([make('a'), make('gone'), make('bad')], revoke);
    expect(outcome).toEqual({ revoked: 2, failed: 1 });
    expect(revoke).toHaveBeenCalledTimes(3);
    expect(revokedMessage(outcome)).toBe('2 déconnectées, 1 en échec.');
    expect(revokedMessage({ revoked: 1, failed: 0 })).toBe('Session déconnectée.');
    expect(revokedMessage({ revoked: 0, failed: 2 })).toBe('2 sessions n’ont pas pu être déconnectées.');
  });
});
