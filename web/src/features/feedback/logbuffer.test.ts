import { beforeEach, describe, expect, it } from 'vitest';
import { clearLog, LOG_CAPACITY, log, loggedFetch, logText } from './logbuffer';

describe('logbuffer', () => {
  beforeEach(clearLog);

  it('is bounded', () => {
    for (let i = 0; i < LOG_CAPACITY + 50; i++) log('I', `ligne ${i}`);
    const lines = logText().split('\n');
    expect(lines).toHaveLength(LOG_CAPACITY);
    expect(lines[0]).toMatch(/ligne 50$/);
  });

  it('records method, route, status and duration, never the body or query', async () => {
    const fetcher = loggedFetch(async () => new Response('{"secret":"x"}', { status: 404 }));
    await fetcher('http://api.test/api/v1/nests/42?q=Jean', { method: 'post', body: '{"password":"p"}', headers: { Authorization: 'Bearer t' } });
    const text = logText();
    expect(text).toMatch(/ W POST \/api\/v1\/nests\/42 404 \d+ ms$/);
    for (const leak of ['secret', 'password', 'Bearer', 'Jean']) expect(text).not.toContain(leak);
  });

  it('records network failures', async () => {
    const fetcher = loggedFetch(async () => {
      throw new TypeError('fail');
    });
    await expect(fetcher('/api/v1/me')).rejects.toThrow();
    expect(logText()).toMatch(/ E GET \/api\/v1\/me réseau \d+ ms$/);
  });
});
