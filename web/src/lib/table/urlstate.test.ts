import { describe, expect, it } from 'vitest';
import { cycleSort, parseColumns, parseSort, serializeColumns, serializeSort } from './urlstate.svelte';

describe('sort url state', () => {
  it('round-trips', () => {
    expect(serializeSort(parseSort('species,-observed_at'))).toBe('species,-observed_at');
    expect(parseSort(null)).toEqual([]);
  });
  it('cycles asc, desc, none', () => {
    let s = cycleSort([], 'species', false);
    expect(s).toEqual([{ key: 'species', desc: false }]);
    s = cycleSort(s, 'species', false);
    expect(s).toEqual([{ key: 'species', desc: true }]);
    s = cycleSort(s, 'species', false);
    expect(s).toEqual([]);
  });
  it('adds a secondary key with shift', () => {
    const s = cycleSort([{ key: 'species', desc: false }], 'observed_at', true);
    expect(serializeSort(s)).toBe('species,observed_at');
    expect(serializeSort(cycleSort(s, 'observed_at', true))).toBe('species,-observed_at');
    expect(serializeSort(cycleSort(cycleSort(s, 'observed_at', true), 'observed_at', true))).toBe('species');
  });
});

describe('columns url state', () => {
  it('drops unknown keys and falls back to defaults', () => {
    expect(parseColumns('a,zz,b', ['a', 'b'], ['a'])).toEqual(['a', 'b']);
    expect(parseColumns('zz', ['a', 'b'], ['a'])).toEqual(['a']);
    expect(serializeColumns(['a'], ['a'])).toBeNull();
    expect(serializeColumns(['b', 'a'], ['a', 'b'])).toBe('b,a');
  });
});

describe('legacy sort ids', () => {
  it('maps the former workspace ids onto column keys', () => {
    expect(parseSort('-departement,maj,species')).toEqual([
      { key: 'departement_code', desc: true },
      { key: 'updated_at', desc: false },
      { key: 'species', desc: false },
    ]);
  });
});
