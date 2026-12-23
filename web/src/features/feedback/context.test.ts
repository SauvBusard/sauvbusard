import { describe, expect, it } from 'vitest';
import { buildContext, deviceClass, osVersion } from './context';

const env = {
  version: '0.1.0+abc1234',
  userAgent: 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36',
  platformHint: null,
  width: 1440,
  height: 900,
  dpr: 2,
  locale: 'fr-FR',
  theme: 'dark',
  online: true,
  route: '/nids/:id',
};

describe('buildContext', () => {
  it('keeps only the contract keys with a route template', () => {
    expect(buildContext(env)).toEqual({
      app_version: '0.1.0+abc1234',
      platform: 'web',
      os_version: 'Linux, Chrome 140',
      device_class: 'desktop',
      screen: '1440x900@2',
      locale: 'fr-FR',
      theme: 'dark',
      network: 'online',
      route: '/nids/:id',
    });
  });

  it('desensitises values', () => {
    const ctx = buildContext({ ...env, route: '/utilisateurs/0190f2a4-1b2c-7d3e-8f40-123456789abc', online: false });
    expect(ctx.route).toBe('/utilisateurs/<id>');
    expect(ctx.network).toBe('offline');
  });

  it('classifies devices and systems', () => {
    expect(deviceClass(390)).toBe('phone');
    expect(deviceClass(800)).toBe('tablet');
    expect(osVersion('Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) Version/18.1 Safari/604.1', null)).toBe('iOS 18, Safari 18');
    expect(osVersion('', 'Linux')).toBe('Linux');
  });
});
