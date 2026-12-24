import { describe, expect, it } from 'vitest';
import { MAX_URL_CHARS, issueUrl } from './github';

const context = { version: '0.2.0', platform: 'web', os: 'Linux, Chrome 140', screen: '/carte' };

describe('issueUrl', () => {
  it('prefills a public issue on the project repository', () => {
    const url = new URL(issueUrl({ category: 'bug', description: 'La carte reste blanche près de 48.69214, 6.18432 nid 26CP10175A par obs_alice', steps: 'Zoomer', context, names: ['obs_alice'] }));
    expect(url.origin + url.pathname).toBe('https://github.com/SauvBusard/sauvbusard/issues/new');
    expect(url.searchParams.get('labels')).toBe('feedback,bug,site');
    expect(url.searchParams.get('title')).toMatch(/^\[site\] Bug : La carte reste blanche/);
    const body = url.searchParams.get('body') ?? '';
    for (const part of ['Zoomer', '- Type : bug', '- Version : 0.2.0', '- Plateforme : web Linux, Chrome 140', '- Écran : /carte']) expect(body).toContain(part);
    for (const leak of ['48.69214', '26CP10175A', 'obs_alice']) expect(url.toString()).not.toContain(leak);
  });

  it('labels ideas as enhancements', () => {
    expect(new URL(issueUrl({ category: 'idea', description: 'Mode sombre', steps: '', context })).searchParams.get('labels')).toBe('feedback,enhancement,site');
  });

  it('stays under the length budget', () => {
    const url = issueUrl({ category: 'bug', description: 'é très long '.repeat(2000), steps: 'étape é\n'.repeat(800), context });
    expect(url.length).toBeLessThanOrEqual(MAX_URL_CHARS);
    expect(new URL(url).searchParams.get('body')).toContain('## Contexte technique');
  });
});
