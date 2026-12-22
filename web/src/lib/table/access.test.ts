import { describe, expect, it } from 'vitest';
import {
  allowedTransitions,
  authorLabel,
  canEditNest,
  canExportExactSheet,
  canNavigateTo,
  canSeeFarmerContact,
  canTrashNest,
  canTrashObservation,
  selectionVerdict,
  stripSensitiveNest,
  stripSensitiveObservation,
  type Owned,
  type Viewer,
} from './access';

const alice: Viewer = { id: 'a', role: 'observer', sectorIds: [] };
const chloe: Viewer = { id: 'c', role: 'coordinator', sectorIds: ['nord'] };
const dan: Viewer = { id: 'd', role: 'admin', sectorIds: [] };
const nest = (over: Partial<Owned> = {}): Owned => ({ author_id: 'b', sector_id: 'nord', location_precision: 'exact', ...over });

describe('farmer contact', () => {
  it('is visible to author, sector coordinator and admin on exact records only', () => {
    expect(canSeeFarmerContact({ ...alice, id: 'b' }, nest())).toBe(true);
    expect(canSeeFarmerContact(chloe, nest())).toBe(true);
    expect(canSeeFarmerContact(dan, nest())).toBe(true);
  });
  it('is hidden from other observers and coordinators of another sector', () => {
    expect(canSeeFarmerContact(alice, nest())).toBe(false);
    expect(canSeeFarmerContact({ ...chloe, sectorIds: ['sud'] }, nest())).toBe(false);
    expect(canSeeFarmerContact(null, nest())).toBe(false);
  });
  it('is hidden whenever the position is blurred, even for the author', () => {
    expect(canSeeFarmerContact({ ...alice, id: 'b' }, nest({ location_precision: 'blurred' }))).toBe(false);
    expect(canSeeFarmerContact(dan, nest({ location_precision: 'blurred' }))).toBe(false);
  });
});

describe('blurred records', () => {
  it('strips locating fields and contact from a blurred nest', () => {
    const out = stripSensitiveNest(
      { location_precision: 'blurred', lieu_dit: 'Le Grand Champ', commune_insee: '54528', local_code: 'A-01', national_code: '26CP54528A', remarks: 'x', failure_cause: 'y', farmer_contact: 'Agriculteur Fictif', sector_id: 'nord', author_id: 'b' },
      dan,
    );
    expect(out).toMatchObject({ lieu_dit: null, commune_insee: null, local_code: null, national_code: null, remarks: null, failure_cause: null });
    expect('farmer_contact' in out).toBe(false);
  });
  it('keeps the contact of an exact nest for its sector coordinator only', () => {
    const rec = { location_precision: 'exact', farmer_contact: 'Agriculteur Fictif', sector_id: 'nord', author_id: 'b' };
    expect(stripSensitiveNest(rec, chloe).farmer_contact).toBe('Agriculteur Fictif');
    expect('farmer_contact' in stripSensitiveNest(rec, alice)).toBe(false);
  });
  it('empties notes of a blurred sensitive observation and of a hidden author', () => {
    expect(stripSensitiveObservation({ location_precision: 'blurred', sensitive: true, notes: 'secret', author_hidden: false }).notes).toBe('');
    const hidden = stripSensitiveObservation({ location_precision: 'exact', sensitive: false, notes: 'n', author_hidden: true, photos: [1], videos: [2] });
    expect(hidden).toMatchObject({ notes: '', photos: [], videos: [] });
    expect(stripSensitiveObservation({ location_precision: 'exact', sensitive: true, notes: 'ok', author_hidden: false }).notes).toBe('ok');
  });
  it('offers directions only for exact or non sensitive observations', () => {
    expect(canNavigateTo({ location_precision: 'exact', sensitive: true })).toBe(true);
    expect(canNavigateTo({ location_precision: 'blurred', sensitive: false })).toBe(true);
    expect(canNavigateTo({ location_precision: 'blurred', sensitive: true })).toBe(false);
  });
});

describe('permissions', () => {
  it('limits the exact sheet export to sector coordinator and admin', () => {
    expect(canExportExactSheet(chloe, { sector_id: 'nord' })).toBe(true);
    expect(canExportExactSheet(chloe, { sector_id: 'sud' })).toBe(false);
    expect(canExportExactSheet(alice, { sector_id: 'nord' })).toBe(false);
    expect(canExportExactSheet(dan, { sector_id: 'sud' })).toBe(true);
  });
  it('limits transitions to the graph for authors and opens them to coordinators', () => {
    const graph = { protected: ['fledged', 'failed_protected'], located: ['marked'] };
    const all = ['suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared', 'failed_protected', 'failed'];
    const mine = { ...nest({ author_id: 'a' }), status: 'protected' };
    expect(allowedTransitions(alice, mine, graph, all)).toEqual(['fledged', 'failed_protected']);
    expect(allowedTransitions(chloe, { ...mine, author_id: 'b' }, graph, all)).toHaveLength(7);
    expect(allowedTransitions(alice, { ...mine, author_id: 'b' }, graph, all)).toEqual([]);
  });
  it('trashes observations by author or admin only', () => {
    expect(canTrashObservation(alice, { author_id: 'a' })).toBe(true);
    expect(canTrashObservation(alice, { author_id: 'b' })).toBe(false);
    expect(canTrashObservation(dan, { author_id: 'b' })).toBe(true);
    expect(canTrashObservation(chloe, { author_id: 'b' })).toBe(false);
  });
  it('counts foreign items of a selection', () => {
    const rows = [nest({ author_id: 'a' }), nest({ author_id: 'b' })];
    expect(selectionVerdict(rows, (r) => r.author_id === 'a')).toEqual({ allowed: false, foreign: 1 });
  });
  it('labels hidden and deleted authors', () => {
    expect(authorLabel({ author_hidden: true, author_pseudonym: null, author_id: null })).toBe('Utilisateur masqué');
    expect(authorLabel({ author_hidden: false, author_pseudonym: null, author_id: null })).toBe('Compte supprimé');
    expect(authorLabel({ author_hidden: false, author_pseudonym: 'obs_alice', author_id: 'a' })).toBe('obs_alice');
  });
});

describe('blurred nests are read-only', () => {
  it('refuses edit, trash and transitions on a blurred nest whoever looks', () => {
    const blurred = { ...nest({ author_id: 'a' }), location_precision: 'blurred' as const, status: 'protected' };
    for (const v of [alice, chloe, dan]) {
      expect(canEditNest(v, blurred)).toBe(false);
      expect(canTrashNest(v, blurred)).toBe(false);
      expect(allowedTransitions(v, blurred, { protected: ['fledged'] }, ['fledged'])).toEqual([]);
    }
  });
});
