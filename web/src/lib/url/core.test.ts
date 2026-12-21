import { describe, expect, it } from 'vitest';
import {
  COALESCE_MS,
  MAX_SELECTION,
  UrlWriter,
  canonicalSearch,
  decodeSel,
  decodeView,
  emptyFilters,
  encodeSel,
  encodeView,
  filtersToChanges,
  normalizeValue,
  readFilters,
  registerParam,
  type HistoryHost,
} from './core';

function fakeHost(start = '/nids') {
  const entries: string[] = [start];
  let index = 0;
  let clock = 1_000;
  const events: string[] = [];
  const host: HistoryHost = {
    location: () => {
      const url = new URL(entries[index]!, 'http://x.test');
      return { pathname: url.pathname, search: url.search, hash: url.hash };
    },
    push: (url) => {
      entries.splice(index + 1);
      entries.push(url);
      index++;
      events.push(`push ${url}`);
    },
    replace: (url) => {
      entries[index] = url;
      events.push(`replace ${url}`);
    },
    emit: () => events.push('emit'),
    now: () => clock,
  };
  return {
    host,
    entries,
    events,
    current: () => entries[index]!,
    tick: (ms: number) => (clock += ms),
    back: () => index--,
  };
}

const canon = (query: string, defaults?: Record<string, string>) => canonicalSearch(new URLSearchParams(query), { defaults });

describe('canonical form', () => {
  it('sorts keys alphabetically and is stable whatever the input order', () => {
    expect(canon('statut=located&esp=pygargus&annee=2026')).toBe('?annee=2026&esp=pygargus&statut=located');
    expect(canon('annee=2026&esp=pygargus&statut=located')).toBe('?annee=2026&esp=pygargus&statut=located');
  });

  it('omits defaults, empty values and returns an empty string when nothing is left', () => {
    expect(canon('fond=plan&q=&esp=')).toBe('');
    expect(canon('fond=ortho')).toBe('?fond=ortho');
    expect(canon('tri=-date', { tri: '-date' })).toBe('');
  });

  it('sorts and dedupes unordered lists, keeps order of ordered ones', () => {
    expect(canon('esp=pygargus,cineraceus,pygargus')).toBe('?esp=cineraceus%2Cpygargus');
    expect(canon('cols=zeta,alpha,zeta')).toBe('?cols=zeta%2Calpha');
    expect(canon('tri=-date,espece')).toBe('?tri=-date%2Cespece');
  });

  it('drops invalid values of known keys and keeps unknown keys unless strict', () => {
    expect(canon('du=2026-02-30&au=2026-02-28&indice=2&annee=abc&mes=0&foo=bar')).toBe('?au=2026-02-28&foo=bar');
    expect(canonicalSearch(new URLSearchParams('esp=a&foo=bar&suite=%2Fnids'), { strict: true })).toBe('?esp=a&suite=%2Fnids');
  });

  it('is idempotent', () => {
    const once = canon('vue=6.123456,48.7,9.04&partage=0.500&sel=o:a1,n:b2&fiche=n:b2&couches=nids,obs');
    expect(canon(once.slice(1))).toBe(once);
  });
});

describe('codecs', () => {
  it('round-trips the map view with 4 decimals and 1 decimal zoom', () => {
    const text = encodeView({ lon: 6.1234567, lat: 48.7, zoom: 9.04 });
    expect(text).toBe('6.1235,48.7000,9.0');
    expect(decodeView(text)).toEqual({ lon: 6.1235, lat: 48.7, zoom: 9 });
    expect(canon(`vue=${text}`)).toBe('?vue=6.1235%2C48.7000%2C9.0');
    expect(decodeView('200,48,5')).toBeNull();
    expect(decodeView('1,2')).toBeNull();
    expect(decodeView('a,b,c')).toBeNull();
  });

  it('round-trips the selection with type prefixes and refuses more than 50', () => {
    const items = [{ kind: 'o' as const, id: 'id-1' }, { kind: 'n' as const, id: 'id-2' }];
    expect(decodeSel(encodeSel(items))).toEqual(items);
    const many = Array.from({ length: MAX_SELECTION + 1 }, (_, i) => ({ kind: 'o' as const, id: `id${i}` }));
    expect(encodeSel(many)).toBeNull();
    expect(decodeSel('x:1,o:ok,o:ok,o:b a d')).toEqual([{ kind: 'o', id: 'ok' }]);
  });

  it('normalises the split ratio and the fiche target', () => {
    expect(normalizeValue('partage', '0.5000')).toBe('0.5');
    expect(normalizeValue('partage', '0.9')).toBeNull();
    expect(normalizeValue('partage', 'carte')).toBe('carte');
    expect(normalizeValue('fiche', 'n:abc')).toBe('n:abc');
    expect(normalizeValue('fiche', 'z:abc')).toBeNull();
  });

  it('keeps the parameters every screen writes', () => {
    expect(canon('liste=nids&emprise=1&marquage=read&sexe=female&onglet=form&role=admin&type=photo')).toBe(
      '?emprise=1&liste=nids&marquage=read&onglet=form&role=admin&sexe=female&type=photo',
    );
    expect(canon('onglet=chicks')).toBe('?onglet=chicks');
  });

  it('accepts parameters registered by features', () => {
    registerParam('essai', { kind: 'enum', values: ['a', 'b'] });
    expect(canon('essai=a')).toBe('?essai=a');
    expect(canon('essai=c')).toBe('');
  });
});

describe('filters', () => {
  it('round-trips every filter through the URL', () => {
    const filters = {
      ...emptyFilters(),
      esp: ['cineraceus', 'pygargus'],
      du: '2026-04-01',
      au: '2026-07-31',
      annee: 2026,
      statut: ['located', 'protected'],
      indice: '3' as const,
      dep: '54',
      reg: '44',
      secteur: 'sec-1',
      culture: ['ble'],
      protection: ['CGT'],
      accord: ['yes'],
      marque: 'R12',
      auteur: 'u-1',
      mes: true,
      medias: true,
      q: 'ferme du bois',
    };
    const params = new URLSearchParams();
    for (const [k, v] of Object.entries(filtersToChanges(filters))) if (v) params.set(k, v);
    const search = canonicalSearch(params);
    expect(readFilters(new URLSearchParams(search))).toEqual(filters);
  });

  it('clears keys set to empty values', () => {
    expect(filtersToChanges({ esp: [], mes: false, du: null })).toEqual({ esp: null, mes: null, du: null });
  });
});

describe('UrlWriter', () => {
  it('pushes a discrete change then coalesces the next ones within 600 ms into one history entry', () => {
    const h = fakeHost();
    const w = new UrlWriter(h.host);
    w.set({ q: 'b' });
    h.tick(200);
    w.set({ q: 'bu' });
    h.tick(200);
    w.set({ q: 'bus' });
    expect(h.entries).toEqual(['/nids', '/nids?q=bus']);
    h.tick(COALESCE_MS + 1);
    w.set({ q: 'busa' });
    expect(h.entries).toEqual(['/nids', '/nids?q=bus', '/nids?q=busa']);
  });

  it('keeps coalescing while the gesture continues (sliding window)', () => {
    const h = fakeHost();
    const w = new UrlWriter(h.host);
    w.set({ q: 'a' });
    for (let i = 0; i < 5; i++) {
      h.tick(500);
      w.set({ q: `a${i}` });
    }
    expect(h.entries).toHaveLength(2);
  });

  it('does not coalesce after another navigation happened', () => {
    const h = fakeHost();
    const w = new UrlWriter(h.host);
    w.set({ q: 'a' });
    h.host.push('/observations');
    h.tick(100);
    w.set({ q: 'b' });
    expect(h.entries).toEqual(['/nids', '/nids?q=a', '/observations', '/observations?q=b']);
  });

  it('replaces for continuous changes without moving the coalescing window', () => {
    const h = fakeHost();
    const w = new UrlWriter(h.host);
    w.set({ vue: '6,48,9' }, 'replace');
    w.set({ vue: '6.5,48.1,9.5' }, 'replace');
    expect(h.entries).toEqual(['/nids?vue=6.5000%2C48.1000%2C9.5']);
    expect(h.events.filter((e) => e.startsWith('push'))).toHaveLength(0);
  });

  it('ignores no-op changes and does not emit', () => {
    const h = fakeHost('/nids?q=a');
    const w = new UrlWriter(h.host);
    w.set({ q: 'a' });
    w.set({ esp: null });
    expect(h.events).toEqual([]);
  });

  it('omits default values and removes keys', () => {
    const h = fakeHost('/nids?q=a');
    const w = new UrlWriter(h.host);
    w.set({ fond: 'plan', q: null });
    expect(h.current()).toBe('/nids');
  });

  it('keeps the hash and unknown keys', () => {
    const h = fakeHost('/sql?extra=1#q=abc');
    const w = new UrlWriter(h.host);
    w.set({ esp: 'pygargus' });
    expect(h.current()).toBe('/sql?esp=pygargus&extra=1#q=abc');
  });

  it('drops the selection when the URL would exceed 2000 characters', () => {
    const h = fakeHost();
    const w = new UrlWriter(h.host);
    w.set({ sel: 'o:' + 'a'.repeat(60), q: 'x'.repeat(128) });
    const long = Array.from({ length: 50 }, (_, i) => `o:${'a'.repeat(60)}${i}`).join(',');
    w.set({ sel: long, marque: 'm' });
    expect(h.current().length).toBeLessThanOrEqual(2000);
    expect(h.current()).not.toContain('sel=');
  });

  it('normalises an incoming URL: removes unknown and invalid parameters with a replace', () => {
    const h = fakeHost('/nids?zzz=1&du=bad&esp=pygargus&annee=2026');
    const w = new UrlWriter(h.host);
    w.normalize();
    expect(h.current()).toBe('/nids?annee=2026&esp=pygargus');
    expect(h.events.some((e) => e.startsWith('push'))).toBe(false);
    h.events.length = 0;
    w.normalize();
    expect(h.events).toEqual([]);
  });
});
