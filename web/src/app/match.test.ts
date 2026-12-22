import { describe, expect, it } from 'vitest';
import { compile, documentTitle, matchPath, normalizePath, safeNext } from './match';
import type { RouteDef } from './types';

const page = () => Promise.resolve({ default: (() => null) as never });
const def = (path: string): RouteDef => ({ path, load: page, title: path, crumbs: [], access: 'public' });
const table = compile([def('/'), def('/nids'), def('/nids/:id'), def('/nids/nouveau'), def('/observations/:id'), def('/admin/utilisateurs/:id')]);

describe('router matching', () => {
  it('prefers static segments over parameters', () => {
    expect(matchPath(table, '/nids/nouveau')?.def.path).toBe('/nids/nouveau');
    expect(matchPath(table, '/nids/abc')).toEqual({ def: expect.objectContaining({ path: '/nids/:id' }), params: { id: 'abc' } });
  });

  it('matches the root and rejects unknown paths', () => {
    expect(matchPath(table, '/')?.def.path).toBe('/');
    expect(matchPath(table, '/inconnu')).toBeNull();
    expect(matchPath(table, '/nids/a/b')).toBeNull();
  });

  it('strips the base and trailing slashes', () => {
    expect(normalizePath('/app/nids/', '/app/')).toBe('/nids');
    expect(normalizePath('/', '/')).toBe('/');
  });

  it('only follows internal next paths', () => {
    expect(safeNext('/carte?esp=pygargus')).toBe('/carte?esp=pygargus');
    expect(safeNext('//evil.example')).toBe('/carte');
    expect(safeNext('https://evil.example')).toBe('/carte');
    expect(safeNext(null)).toBe('/carte');
  });

  it('keeps deep links and rejects every open redirect form', () => {
    expect(safeNext('/nids')).toBe('/nids');
    expect(safeNext('/nids?statut=actif&sel=a%2Cb')).toBe('/nids?statut=actif&sel=a%2Cb');
    for (const bad of ['/\\evil.example', '/\\/evil.example', '\\\\evil.example', '/\t/evil.example', '/\n/evil.example', '/\u0000/evil', 'javascript:alert(1)', 'http://evil.example', '%2F%2Fevil.example', '/%5Cevil', 'evil.example', '', ' //evil.example']) {
      expect(safeNext(bad), JSON.stringify(bad)).toBe(bad === '/%5Cevil' ? '/%5Cevil' : '/carte');
    }
  });

  it('builds the document title in reverse crumb order', () => {
    expect(documentTitle('26CP54528A', [{ label: 'Terrain' }, { label: 'Nids' }, { label: '26CP54528A' }])).toBe('26CP54528A · Nids · Terrain · SauvBusard');
  });
});
