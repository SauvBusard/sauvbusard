import { describe, expect, it } from 'vitest';
import { buildContext, osVersion } from './context';

const env = {
  version: '0.1.0+abc1234',
  userAgent: 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36',
  platformHint: null,
  route: '/nids/:id',
};

describe('buildContext', () => {
  it('keeps only non-personal technical keys', () => {
    expect(buildContext(env)).toEqual({ version: '0.1.0+abc1234', platform: 'web', os: 'Linux, Chrome 140', screen: '/nids/:id' });
  });

  it('desensitises values', () => {
    expect(buildContext({ ...env, route: '/utilisateurs/0190f2a4-1b2c-7d3e-8f40-123456789abc' }).screen).toBe('/utilisateurs/<id>');
  });

  it('names the system', () => {
    expect(osVersion('Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) Version/18.1 Safari/604.1', null)).toBe('iOS 18, Safari 18');
    expect(osVersion('', 'Linux')).toBe('Linux');
  });
});
