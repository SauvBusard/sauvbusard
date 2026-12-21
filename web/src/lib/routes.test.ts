import { describe, expect, it } from 'vitest';
import { pathToRoute, routeHref } from './routes';

describe('routes', () => {
  it('resolves paths at the root', () => {
    expect(pathToRoute('/', '/')).toBe('dashboard');
    expect(pathToRoute('/sql', '/')).toBe('sql');
    expect(pathToRoute('/nids/', '/')).toBe('nids');
    expect(pathToRoute('/inconnu', '/')).toBe('notfound');
  });

  it('resolves paths under a base', () => {
    expect(pathToRoute('/sauvbusard/', '/sauvbusard/')).toBe('dashboard');
    expect(pathToRoute('/sauvbusard/marques', '/sauvbusard/')).toBe('marques');
  });

  it('builds hrefs under a base', () => {
    expect(routeHref('donnees', '/sauvbusard/')).toBe('/sauvbusard/donnees');
    expect(routeHref('dashboard', '/')).toBe('/');
  });
});
