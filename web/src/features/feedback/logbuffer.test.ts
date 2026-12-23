import { beforeEach, describe, expect, it } from 'vitest';
import { clearLog, LOG_CAPACITY, log, loggedFetch, logText } from './logbuffer';

describe('logbuffer', () => {
  beforeEach(clearLog);

  it('is bounded', () => {
    for (let i = 0; i < LOG_CAPACITY + 50; i++) log('I', `ligne ${i} ${i % 2 ? 'impaire' : 'paire'}`);
    const lines = logText().split('\n');
    expect(lines).toHaveLength(LOG_CAPACITY);
    expect(lines[0]).toMatch(/ligne 50 paire$/);
  });

  it('collapses consecutive similar lines into one with a counter', () => {
    const at = new Date(2026, 0, 1, 12, 0, 0);
    for (const colour of ['#ff0000', '#00ff00', 'rgb(1, 2, 3)']) log('W', `console Style fill-color ${colour} unsupported`, at);
    log('W', 'console tuile 14/8/5 absente', at);
    log('W', 'console tuile 14/8/6 absente', at);
    log('I', 'démarrage', at);
    log('W', 'console tuile 14/8/7 absente', at);
    expect(logText().split('\n')).toEqual([
      '12:00:00.000 W console Style fill-color #ff0000 unsupported (×3)',
      '12:00:00.000 W console tuile 14/8/5 absente (×2)',
      '12:00:00.000 I démarrage',
      '12:00:00.000 W console tuile 14/8/7 absente',
    ]);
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
