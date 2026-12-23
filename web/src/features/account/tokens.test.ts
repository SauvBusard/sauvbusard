import { describe, expect, it } from 'vitest';
import { ApiError } from '../../lib/api';
import { activeCount, canWrite, createMessage, isActive, tokensApi, validName, type AccessToken } from './tokens';

const NOW = Date.parse('2026-12-22T10:00:00Z');
const token = (id: string, expires: string): AccessToken => ({ id, name: id, created_at: '2026-12-01T00:00:00Z', expires_at: expires, last_used_at: null });

describe('tokens', () => {
  it('counts only unexpired tokens', () => {
    const list = [token('a', '2027-01-01T00:00:00Z'), token('b', '2026-12-01T00:00:00Z')];
    expect(isActive(list[1]!, NOW)).toBe(false);
    expect(activeCount(list, NOW)).toBe(1);
  });

  it('validates the name length', () => {
    expect(validName('  ')).toBe(false);
    expect(validName('assistant MCP')).toBe(true);
    expect(validName('x'.repeat(61))).toBe(false);
  });

  it('sends the re-authentication fields only when a code is given', async () => {
    const bodies: unknown[] = [];
    const api = tokensApi(async (_path, init) => {
      bodies.push(init?.body);
      return {} as never;
    });
    await api.create(' mcp ', 90, { password: 'pw' });
    await api.create('mcp', 30, { password: 'pw', code: '123 456' });
    expect(bodies[0]).toEqual({ name: 'mcp', expires_in_days: 90, scopes: ['read'], password: 'pw' });
    expect(bodies[1]).toEqual({ name: 'mcp', expires_in_days: 30, scopes: ['read'], password: 'pw', code: '123456' });
  });

  it('asks for the write scope only when the box is ticked', async () => {
    const bodies: unknown[] = [];
    const api = tokensApi(async (_path, init) => {
      bodies.push(init?.body);
      return {} as never;
    });
    await api.create('mcp', 90, { password: 'pw' }, true);
    expect(bodies[0]).toMatchObject({ scopes: ['read', 'write'] });
    expect(canWrite({ scopes: ['read', 'write'] })).toBe(true);
    expect(canWrite({ scopes: ['read'] })).toBe(false);
    expect(canWrite({})).toBe(false);
  });

  it('explains the 5-token limit', () => {
    expect(createMessage(new ApiError(409, null))).toMatch(/5 jetons actifs/);
  });
});
