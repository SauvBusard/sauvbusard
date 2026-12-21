import { describe, expect, it } from 'vitest';
import type { MediaItem } from '../../lib/media/types';
import { captionOf, countLabel, filtersFromSearch, filtersToParams, filtersToQuery, groupByDay, isFiltered, isSelectable, mergePage, toggleSelected } from './logic';

function item(id: string, date: string, author = 'u1'): MediaItem {
  return {
    kind: 'photo',
    photo: { id, author_id: author } as MediaItem['photo'],
    video: null,
    parent_type: 'observation',
    parent_id: 'p',
    parent_label: 'x',
    species: 'pygargus',
    date,
    author_pseudonym: 'a',
    author_hidden: false,
  };
}

describe('library logic', () => {
  it('round-trips filters through the URL', () => {
    const f = filtersFromSearch('?espece=pygargus,cyaneus&du=2026-06-01&au=bad&type=video&mine=1');
    expect(f).toEqual({ species: ['pygargus', 'cyaneus'], from: '2026-06-01', to: '', type: 'video', mine: true });
    expect(filtersToParams(f)).toEqual({ espece: 'pygargus,cyaneus', du: '2026-06-01', au: null, type: 'video', mine: '1' });
    expect(filtersToQuery(f, 'c1')).toMatchObject({ species: 'pygargus,cyaneus', type: 'video', mine: true, cursor: 'c1', limit: 60 });
    expect(isFiltered(filtersFromSearch(''))).toBe(false);
  });
  it('groups consecutive items by day', () => {
    const groups = groupByDay([item('a', '2026-06-14'), item('b', '2026-06-14'), item('c', '2026-06-13')]);
    expect(groups.map((g) => [g.date, g.items.length])).toEqual([['2026-06-14', 2], ['2026-06-13', 1]]);
  });
  it('merges pages without duplicates', () => {
    expect(mergePage([item('a', 'd')], [item('a', 'd'), item('b', 'd')]).length).toBe(2);
  });
  it('only lets users select their own media', () => {
    expect(isSelectable(item('a', 'd', 'me'), 'me')).toBe(true);
    expect(isSelectable(item('a', 'd', 'other'), 'me')).toBe(false);
    expect(isSelectable(item('a', 'd', 'me'), null)).toBe(false);
  });
  it('toggles selection immutably', () => {
    const s = new Set(['a']);
    expect([...toggleSelected(s, 'b')]).toEqual(['a', 'b']);
    expect([...toggleSelected(s, 'a')]).toEqual([]);
    expect(s.size).toBe(1);
  });
  it('labels counts', () => {
    expect(countLabel(0, false)).toBe('Aucun média');
    expect(countLabel(60, true)).toBe('60 médias chargés');
    expect(countLabel(1, false)).toBe('1 média');
  });
});

describe('captionOf', () => {
  it('replaces ISO dates with long French dates', () => {
    expect(captionOf('Busard cendré · 2026-08-11')).toBe('Busard cendré · 11 août 2026');
    expect(captionOf('Sans date')).toBe('Sans date');
  });
});
